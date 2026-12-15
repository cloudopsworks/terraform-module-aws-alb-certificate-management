# Validation of the shared input variables.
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

run "spoke_def_too_short" {
  command = plan

  variables {
    spoke_def = "1"
  }

  expect_failures = [var.spoke_def]
}

run "spoke_def_too_long" {
  command = plan

  variables {
    spoke_def = "0001"
  }

  expect_failures = [var.spoke_def]
}

run "spoke_def_valid" {
  command = plan

  variables {
    spoke_def = "999"
  }

  assert {
    condition     = var.spoke_def == "999"
    error_message = "A 3 digit spoke_def must be accepted."
  }
}
