# Several certificates in one call, planned by the real AWS provider.
# OpenTofu mocks give every instance of a resource the same ID, so these runs use the real
# provider with dummy keys instead. Every data source is overridden and the runs only plan,
# so no AWS API is called.

provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

provider "aws" {
  alias                       = "cross_account"
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = data.aws_region.current
  values = {
    region = "us-east-1"
  }
}

override_data {
  target = data.aws_route53_zone.cert_zone
  values = {
    id = "ZLOCAL0000000"
  }
}

override_data {
  target = data.aws_route53_zone.cross_zone
  values = {
    id = "ZCROSS0000000"
  }
}

override_data {
  target = data.aws_lb.this
}

override_data {
  target = data.aws_lb_listener.this
  values = {
    arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-port"
  }
}

override_data {
  target = data.aws_lb_listener.listener
  values = {
    arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-port"
  }
}

variables {
  org = {
    organization_name = "Example"
    organization_unit = "DevOps"
    environment_type  = "production"
    environment_name  = "Prod"
  }
  dns_zone_domain             = "example.com"
  lb_arn                      = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/my-alb/1234567890123456"
  load_balancer_listener_port = 443
  certificates = {
    first = {
      domain_name               = "example.com"
      subject_alternative_names = ["www.example.com", "shop.other.org"]
    }
    second = {
      domain_name   = "api.example.com"
      key_algorithm = "EC_prime256v1"
      listener_port = 8443
    }
    third = {
      domain_name  = "admin.example.com"
      listener_arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-arn"
    }
  }
}

run "settings_are_per_certificate" {
  command = plan

  assert {
    condition     = toset(keys(aws_acm_certificate.this)) == toset(["first", "second", "third"])
    error_message = "One certificate per map key is expected."
  }

  assert {
    condition     = aws_acm_certificate.this["first"].key_algorithm == "RSA_2048" && aws_acm_certificate.this["second"].key_algorithm == "EC_prime256v1"
    error_message = "key_algorithm must not leak between certificates."
  }

  assert {
    condition     = aws_acm_certificate.this["second"].tags["Name"] == "second-devops-prod-production-001-usea1"
    error_message = "Name must use the key of each certificate."
  }
}

run "records_per_certificate" {
  command = plan

  assert {
    condition     = toset(keys(aws_route53_record.validation)) == toset(["first-example.com", "first-www.example.com", "second-api.example.com", "third-admin.example.com"])
    error_message = "Each domain inside the zone needs one record, including SANs."
  }

  assert {
    condition     = length(aws_acm_certificate_validation.this) == 3
    error_message = "Each certificate must be validated."
  }
}

run "listener_per_certificate" {
  command = plan

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["first"].listener_arn, "/module-port")
    error_message = "Without its own listener, a certificate must use load_balancer_listener_port."
  }

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["second"].listener_arn, "/cert-port")
    error_message = "A certificate with listener_port must use that listener."
  }

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["third"].listener_arn, "/cert-arn")
    error_message = "A certificate with listener_arn must use that listener."
  }

  assert {
    condition     = toset(keys(data.aws_lb_listener.listener)) == toset(["second"])
    error_message = "Only certificates with listener_port need their own lookup."
  }
}

run "cross_account_records_per_certificate" {
  command = plan

  variables {
    cross_account = true
  }

  assert {
    condition     = toset(keys(aws_route53_record.cross_validation)) == toset(["first-example.com", "first-www.example.com", "second-api.example.com", "third-admin.example.com"])
    error_message = "Each domain inside the zone needs one cross-account record."
  }

  assert {
    condition     = length(aws_route53_record.validation) == 0
    error_message = "No local record is expected."
  }

  assert {
    condition     = length(aws_acm_certificate_validation.cross) == 3
    error_message = "Each certificate needs a cross-account validation."
  }
}

run "wildcard_domain" {
  command = plan

  variables {
    certificates = {
      wildcard = {
        domain_name = "*.example.com"
      }
    }
  }

  assert {
    condition     = toset(keys(aws_route53_record.validation)) == toset(["wildcard-*.example.com"])
    error_message = "A wildcard domain must get a validation record."
  }
}
