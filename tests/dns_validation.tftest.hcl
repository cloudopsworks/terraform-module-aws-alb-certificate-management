# Route53 zone lookup and DNS validation records.
# Runs with "command = plan" and mocked providers, so it needs no AWS credentials.

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_route53_zone" {
    defaults = {
      id = "ZLOCAL0000000"
    }
  }

  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
      domain_validation_options = [
        {
          domain_name           = "example.com"
          resource_record_name  = "_a.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_a.acm-validations.aws."
        },
        {
          domain_name           = "www.example.com"
          resource_record_name  = "_b.www.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b.acm-validations.aws."
        },
        {
          domain_name           = "other.org"
          resource_record_name  = "_c.other.org."
          resource_record_type  = "CNAME"
          resource_record_value = "_c.acm-validations.aws."
        }
      ]
    }
  }
}

mock_provider "aws" {
  alias = "cross_account"

  mock_data "aws_route53_zone" {
    defaults = {
      id = "ZCROSS0000000"
    }
  }
}

# Distinct ARNs show which lookup supplied the listener.
override_data {
  target = data.aws_lb_listener.listener
  values = {
    arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-port"
  }
}

override_data {
  target = data.aws_lb_listener.this
  values = {
    arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-port"
  }
}

variables {
  org = {
    organization_name = "Example"
    organization_unit = "DevOps"
    environment_type  = "production"
    environment_name  = "Prod"
  }
  dns_zone_domain = "example.com"
  lb_arn          = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/my-alb/1234567890123456"
  certificates = {
    main-cert = {
      domain_name   = "example.com"
      listener_port = 443
    }
  }
}

run "zone_by_domain" {
  command = plan

  assert {
    condition     = length(data.aws_route53_zone.cert_zone) == 1 && length(data.aws_route53_zone.cross_zone) == 0
    error_message = "Only the local zone must be read."
  }

  assert {
    condition     = data.aws_route53_zone.cert_zone[0].name == "example.com"
    error_message = "The zone must be looked up by name."
  }

  assert {
    condition     = data.aws_route53_zone.cert_zone[0].private_zone == false
    error_message = "The zone must be public by default."
  }
}

run "zone_by_id" {
  command = plan

  variables {
    dns_zone_domain = ""
    dns_zone_id     = "Z1234567890ABC"
  }

  assert {
    condition     = data.aws_route53_zone.cert_zone[0].zone_id == "Z1234567890ABC"
    error_message = "The zone must be looked up by ID."
  }

  assert {
    condition     = length(aws_route53_record.validation) == 3
    error_message = "Without dns_zone_domain, every certificate domain gets a record."
  }
}

run "private_zone" {
  command = plan

  variables {
    private_dns_zone = true
  }

  assert {
    condition     = data.aws_route53_zone.cert_zone[0].private_zone == true
    error_message = "The zone must be looked up as private."
  }
}

run "records_only_for_zone_domains" {
  command = plan

  assert {
    condition     = toset(keys(aws_route53_record.validation)) == toset(["main-cert-example.com", "main-cert-www.example.com"])
    error_message = "Only domains inside the zone must get a record."
  }

  assert {
    condition     = length(aws_route53_record.cross_validation) == 0
    error_message = "No cross-account record is expected."
  }
}

run "record_content" {
  command = plan

  assert {
    condition     = aws_route53_record.validation["main-cert-example.com"].name == "_a.example.com."
    error_message = "Record name must come from ACM."
  }

  assert {
    condition     = aws_route53_record.validation["main-cert-example.com"].type == "CNAME"
    error_message = "Record type must come from ACM."
  }

  assert {
    condition     = contains(aws_route53_record.validation["main-cert-example.com"].records, "_a.acm-validations.aws.")
    error_message = "Record value must come from ACM."
  }

  assert {
    condition     = aws_route53_record.validation["main-cert-example.com"].ttl == 300 && aws_route53_record.validation["main-cert-example.com"].allow_overwrite == true
    error_message = "Records must use TTL 300 and allow overwrite."
  }

  assert {
    condition     = aws_route53_record.validation["main-cert-example.com"].zone_id == "ZLOCAL0000000"
    error_message = "Records must be created in the local zone."
  }
}

run "validation_waits_for_all_domains" {
  command = plan

  assert {
    condition     = length(aws_acm_certificate_validation.this["main-cert"].validation_record_fqdns) == 3
    error_message = "Validation must cover every certificate domain."
  }

  assert {
    condition     = aws_acm_certificate_validation.this["main-cert"].timeouts.create == "60m"
    error_message = "Validation must time out after 60 minutes."
  }

  assert {
    condition     = length(aws_acm_certificate_validation.cross) == 0
    error_message = "No cross-account validation is expected."
  }
}

run "external_zone" {
  command = plan

  variables {
    external_dns_zone = true
  }

  assert {
    condition     = length(data.aws_route53_zone.cert_zone) == 0 && length(data.aws_route53_zone.cross_zone) == 0
    error_message = "No Route53 zone must be read."
  }

  assert {
    condition     = length(aws_route53_record.validation) == 0 && length(aws_route53_record.cross_validation) == 0
    error_message = "No validation record must be created."
  }

  assert {
    condition     = length(aws_acm_certificate_validation.this) == 1
    error_message = "The module must still wait for validation."
  }
}
