# Load balancer lookup and listener selection order.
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

override_data {
  target = data.aws_lb_listener.listener_list
  values = {
    arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/list-port"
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

run "certificate_listener_port" {
  command = plan

  variables {
    load_balancer_listener_port = 8443
    load_balancer_listener_arn  = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
  }

  assert {
    condition     = data.aws_lb_listener.listener["main-cert"].port == 443
    error_message = "The listener must be looked up by the certificate port."
  }

  assert {
    condition     = aws_lb_listener_certificate.this["main-cert"].listener_arn == "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-port"
    error_message = "The certificate listener_port must win over module defaults."
  }
}

run "certificate_listener_arn" {
  command = plan

  variables {
    load_balancer_listener_port = 8443
    certificates = {
      main-cert = {
        domain_name   = "example.com"
        listener_port = 443
        listener_arn  = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-arn"
      }
    }
  }

  assert {
    condition     = aws_lb_listener_certificate.this["main-cert"].listener_arn == "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-arn"
    error_message = "The certificate listener_arn must win over every other listener."
  }
}

run "module_listener_port" {
  command = plan

  variables {
    load_balancer_listener_port = 8443
    load_balancer_listener_arn  = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
    certificates = {
      main-cert = {
        domain_name = "example.com"
      }
    }
  }

  assert {
    condition     = data.aws_lb_listener.this[0].port == 8443
    error_message = "The listener must be looked up by the module port."
  }

  assert {
    condition     = length(data.aws_lb_listener.listener) == 0
    error_message = "No per-certificate lookup is expected."
  }

  assert {
    condition     = aws_lb_listener_certificate.this["main-cert"].listener_arn == "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-port"
    error_message = "load_balancer_listener_port must win over load_balancer_listener_arn."
  }
}

run "module_listener_arn" {
  command = plan

  variables {
    lb_arn                     = ""
    load_balancer_listener_arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
    certificates = {
      main-cert = {
        domain_name = "example.com"
      }
    }
  }

  assert {
    condition     = length(data.aws_lb.this) == 0 && length(data.aws_lb_listener.this) == 0
    error_message = "No load balancer lookup is expected without lb_arn."
  }

  assert {
    condition     = aws_lb_listener_certificate.this["main-cert"].listener_arn == "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
    error_message = "load_balancer_listener_arn must be the last fallback."
  }
}

run "module_port_ignored_without_lb_arn" {
  command = plan

  variables {
    lb_arn                      = ""
    load_balancer_listener_port = 8443
    load_balancer_listener_arn  = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
    certificates = {
      main-cert = {
        domain_name = "example.com"
      }
    }
  }

  assert {
    condition     = length(data.aws_lb_listener.this) == 0
    error_message = "The port lookup needs lb_arn."
  }

  assert {
    condition     = aws_lb_listener_certificate.this["main-cert"].listener_arn == "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
    error_message = "load_balancer_listener_arn must be used without lb_arn."
  }
}

run "attaches_validated_certificate" {
  command = plan

  assert {
    condition     = aws_lb_listener_certificate.this["main-cert"].certificate_arn == aws_acm_certificate_validation.this["main-cert"].certificate_arn
    error_message = "The listener must use the validated certificate."
  }
}

run "output_includes_listener_ports" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = [443]
      }
    }
  }

  assert {
    condition     = [for a in output.listener_certificates : a.listener_arn] == ["arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/list-port"]
    error_message = "listener_certificates must include attachments made through listener_ports."
  }
}
