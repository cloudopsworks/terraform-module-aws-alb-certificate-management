# ACM certificate arguments, defaults and tags.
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

run "defaults" {
  command = plan

  assert {
    condition     = aws_acm_certificate.this["main-cert"].domain_name == "example.com"
    error_message = "domain_name must come from the certificate."
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].validation_method == "DNS"
    error_message = "validation_method must default to DNS."
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].key_algorithm == "RSA_2048"
    error_message = "key_algorithm must default to RSA_2048."
  }

  assert {
    condition     = length(aws_acm_certificate.this["main-cert"].options) == 0
    error_message = "No options block is expected by default."
  }

  assert {
    condition     = length(aws_acm_certificate.this["main-cert"].validation_option) == 0
    error_message = "No validation_option block is expected by default."
  }
}

run "no_certificates" {
  command = plan

  variables {
    certificates = {}
  }

  assert {
    condition     = length(aws_acm_certificate.this) == 0
    error_message = "No certificate is expected."
  }

  assert {
    condition     = length(aws_acm_certificate_validation.this) == 0
    error_message = "No validation is expected."
  }

  assert {
    condition     = length(aws_route53_record.validation) == 0
    error_message = "No validation record is expected."
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this) == 0
    error_message = "No listener certificate is expected."
  }

  assert {
    condition     = length(output.certificates) == 0 && length(output.listener_certificates) == 0
    error_message = "Outputs must be empty."
  }
}

run "subject_alternative_names" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name               = "example.com"
        listener_port             = 443
        subject_alternative_names = ["www.example.com", "api.example.com"]
      }
    }
  }

  assert {
    condition     = contains(aws_acm_certificate.this["main-cert"].subject_alternative_names, "www.example.com") && contains(aws_acm_certificate.this["main-cert"].subject_alternative_names, "api.example.com")
    error_message = "All SANs must be passed to the certificate."
  }
}

run "key_algorithm_rsa_3072" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        key_algorithm = "RSA_3072"
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].key_algorithm == "RSA_3072"
    error_message = "key_algorithm must be RSA_3072."
  }
}

run "key_algorithm_rsa_4096" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        key_algorithm = "RSA_4096"
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].key_algorithm == "RSA_4096"
    error_message = "key_algorithm must be RSA_4096."
  }
}

run "key_algorithm_ec_prime256v1" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        key_algorithm = "EC_prime256v1"
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].key_algorithm == "EC_prime256v1"
    error_message = "key_algorithm must be EC_prime256v1."
  }
}

run "key_algorithm_ec_secp384r1" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        key_algorithm = "EC_secp384r1"
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].key_algorithm == "EC_secp384r1"
    error_message = "key_algorithm must be EC_secp384r1."
  }
}

run "transparency_logging_enabled" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        options = {
          certificate_transparency_logging_preference = true
        }
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].options[0].certificate_transparency_logging_preference == "ENABLED"
    error_message = "true must be converted to ENABLED."
  }
}

run "transparency_logging_disabled" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        options = {
          certificate_transparency_logging_preference = false
        }
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].options[0].certificate_transparency_logging_preference == "DISABLED"
    error_message = "false must be converted to DISABLED."
  }
}

run "empty_options" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        options       = {}
      }
    }
  }

  assert {
    condition     = length(aws_acm_certificate.this["main-cert"].options) == 0
    error_message = "An empty options map must not create an options block."
  }
}

run "validation_option" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        validation_option = [
          {
            domain_name       = "www.example.com"
            validation_domain = "example.com"
          }
        ]
      }
    }
  }

  assert {
    condition     = length(aws_acm_certificate.this["main-cert"].validation_option) == 1
    error_message = "One validation_option block is expected."
  }

  assert {
    condition     = one(aws_acm_certificate.this["main-cert"].validation_option).domain_name == "www.example.com" && one(aws_acm_certificate.this["main-cert"].validation_option).validation_domain == "example.com"
    error_message = "validation_option values must be passed through."
  }
}

run "name_tag" {
  command = plan

  assert {
    condition     = aws_acm_certificate.this["main-cert"].tags["Name"] == "main-cert-devops-prod-production-001-usea1"
    error_message = "Name must be the certificate key followed by the system name."
  }
}

run "name_tag_uses_spoke_def" {
  command = plan

  variables {
    spoke_def = "042"
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].tags["Name"] == "main-cert-devops-prod-production-042-usea1"
    error_message = "Name must contain spoke_def."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    extra_tags = {
      team  = "platform"
      owner = "extra"
    }
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        tags = {
          owner = "certificate"
          Name  = "ignored"
        }
      }
    }
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].tags["team"] == "platform"
    error_message = "extra_tags must be applied."
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].tags["owner"] == "certificate"
    error_message = "Certificate tags must override extra_tags."
  }

  assert {
    condition     = aws_acm_certificate.this["main-cert"].tags["Name"] == "main-cert-devops-prod-production-001-usea1"
    error_message = "The Name tag is always set by the module."
  }
}
