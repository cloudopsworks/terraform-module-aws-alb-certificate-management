# DNS validation through the aws.cross_account provider.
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

run "disabled_when_null" {
  command = plan

  variables {
    cross_account = null
  }

  assert {
    condition     = length(aws_route53_record.cross_validation) == 0 && length(aws_route53_record.validation) == 2
    error_message = "A null value must fall back to false."
  }
}

run "enabled" {
  command = plan

  variables {
    cross_account = true
  }

  assert {
    condition     = length(data.aws_route53_zone.cert_zone) == 0 && length(data.aws_route53_zone.cross_zone) == 1
    error_message = "Only the cross-account zone must be read."
  }

  assert {
    condition     = data.aws_route53_zone.cross_zone[0].name == "example.com"
    error_message = "The cross-account zone must be looked up by name."
  }

  assert {
    condition     = length(aws_route53_record.validation) == 0
    error_message = "No local record is expected."
  }

  assert {
    condition     = toset(keys(aws_route53_record.cross_validation)) == toset(["main-cert-example.com", "main-cert-www.example.com"])
    error_message = "Only domains inside the zone must get a record."
  }

  assert {
    condition     = aws_route53_record.cross_validation["main-cert-example.com"].zone_id == "ZCROSS0000000"
    error_message = "Records must be created in the cross-account zone."
  }

  assert {
    condition     = length(aws_acm_certificate_validation.cross) == 1
    error_message = "The cross-account validation must be created."
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this) == 1
    error_message = "The certificate must still be attached."
  }
}

run "zone_by_id" {
  command = plan

  variables {
    cross_account   = true
    dns_zone_domain = ""
    dns_zone_id     = "Z1234567890ABC"
  }

  assert {
    condition     = data.aws_route53_zone.cross_zone[0].zone_id == "Z1234567890ABC"
    error_message = "The cross-account zone must be looked up by ID."
  }
}

run "private_zone" {
  command = plan

  variables {
    cross_account    = true
    private_dns_zone = true
  }

  assert {
    condition     = data.aws_route53_zone.cross_zone[0].private_zone == true
    error_message = "The cross-account zone must be looked up as private."
  }
}

run "external_zone" {
  command = plan

  variables {
    cross_account     = true
    external_dns_zone = true
  }

  assert {
    condition     = length(data.aws_route53_zone.cross_zone) == 0 && length(aws_route53_record.cross_validation) == 0
    error_message = "An external zone must disable cross-account records."
  }
}
