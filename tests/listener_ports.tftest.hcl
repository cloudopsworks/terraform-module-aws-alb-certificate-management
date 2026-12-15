# One certificate attached to several listeners with listener_ports.
# Uses the real AWS provider with dummy keys, because OpenTofu mocks give every attachment the
# same ID. Every data source is overridden and the runs only plan, so no AWS API is called.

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
}

run "several_ports" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = [443, 8443]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["main-cert-443", "main-cert-8443"])
    error_message = "The certificate must be attached once per port, without listener_port."
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this) == 0
    error_message = "No single attachment is expected."
  }

  assert {
    condition     = data.aws_lb_listener.listener_list["443"].port == 443 && data.aws_lb_listener.listener_list["8443"].port == 8443
    error_message = "Each listener must be looked up by its port."
  }

  assert {
    condition     = alltrue([for a in aws_lb_listener_certificate.this_list : endswith(a.listener_arn, "/list-port")])
    error_message = "Attachments must use the listeners found by port."
  }

  assert {
    condition     = length(aws_acm_certificate.this) == 1
    error_message = "Only one certificate must be created."
  }
}

run "wins_over_listener_port" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_port  = 9443
        listener_ports = [443, 8443]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["main-cert-443", "main-cert-8443"])
    error_message = "listener_ports must win over listener_port."
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this) == 0 && length(data.aws_lb_listener.listener) == 0
    error_message = "listener_port must be ignored."
  }
}

run "wins_over_module_defaults" {
  command = plan

  variables {
    load_balancer_listener_port = 9443
    load_balancer_listener_arn  = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/module-arn"
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = [443, 8443]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["main-cert-443", "main-cert-8443"])
    error_message = "listener_ports must win over module defaults."
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this) == 0
    error_message = "Module defaults must be ignored."
  }
}

run "listener_arn_wins" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_arn   = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/cert-arn"
        listener_ports = [443, 8443]
      }
    }
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this_list) == 0 && length(data.aws_lb_listener.listener_list) == 0
    error_message = "listener_ports must be ignored when listener_arn is set."
  }

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["main-cert"].listener_arn, "/cert-arn")
    error_message = "listener_arn must win over listener_ports."
  }
}

run "duplicate_ports" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = [443, 443, 8443]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["main-cert-443", "main-cert-8443"])
    error_message = "Duplicate ports must be attached once."
  }
}

run "ports_as_strings" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = ["443", "8443"]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["main-cert-443", "main-cert-8443"])
    error_message = "Ports written as strings must be accepted."
  }
}

run "empty_list_uses_listener_port" {
  command = plan

  variables {
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_port  = 443
        listener_ports = []
      }
    }
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this_list) == 0
    error_message = "An empty list must create no list attachment."
  }

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["main-cert"].listener_arn, "/cert-port")
    error_message = "An empty list must fall back to listener_port."
  }
}

run "null_list_uses_module_port" {
  command = plan

  variables {
    load_balancer_listener_port = 443
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = null
      }
    }
  }

  assert {
    condition     = length(aws_lb_listener_certificate.this_list) == 0
    error_message = "A null list must create no list attachment."
  }

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["main-cert"].listener_arn, "/module-port")
    error_message = "A null list must fall back to load_balancer_listener_port."
  }
}

run "certificates_share_a_port" {
  command = plan

  variables {
    certificates = {
      first = {
        domain_name    = "example.com"
        listener_ports = [443, 8443]
      }
      second = {
        domain_name    = "example.com"
        listener_ports = [443]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["first-443", "first-8443", "second-443"])
    error_message = "Each certificate must be attached to its own ports."
  }

  assert {
    condition     = toset(keys(data.aws_lb_listener.listener_list)) == toset(["443", "8443"])
    error_message = "A shared port must be looked up once."
  }
}

run "mixed_certificates" {
  command = plan

  variables {
    load_balancer_listener_port = 443
    certificates = {
      many = {
        domain_name    = "example.com"
        listener_ports = [443, 8443]
      }
      one = {
        domain_name   = "example.com"
        listener_port = 8443
      }
      fallback = {
        domain_name   = "example.com"
        key_algorithm = "EC_prime256v1"
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["many-443", "many-8443"])
    error_message = "Only the certificate with listener_ports must use the list."
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this)) == toset(["one", "fallback"])
    error_message = "Other certificates must keep their single attachment."
  }

  assert {
    condition     = endswith(aws_lb_listener_certificate.this["one"].listener_arn, "/cert-port") && endswith(aws_lb_listener_certificate.this["fallback"].listener_arn, "/module-port")
    error_message = "Other certificates must keep their listener."
  }
}

run "cross_account" {
  command = plan

  variables {
    cross_account = true
    certificates = {
      main-cert = {
        domain_name    = "example.com"
        listener_ports = [443, 8443]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_lb_listener_certificate.this_list)) == toset(["main-cert-443", "main-cert-8443"])
    error_message = "listener_ports must work with cross-account validation."
  }
}
