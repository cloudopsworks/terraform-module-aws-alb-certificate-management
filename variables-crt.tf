##
# (c) 2021-2026
#     Cloud Ops Works LLC - https://cloudops.works/
#     Find us on:
#       GitHub: https://github.com/cloudopsworks
#       WebSite: https://cloudops.works
#     Distributed Under Apache v2.0 License
#

## Route53 zone used for DNS validation.
# Set either dns_zone_domain or dns_zone_id, not both. With dns_zone_domain set, validation
# records are created only for certificate domains that end with that name.
#
# dns_zone_domain: "example.com"    # (Optional) DNS zone name. Required unless dns_zone_id is set or external_dns_zone is true. Default: "".
variable "dns_zone_domain" {
  description = "(Optional) DNS zone name used for certificate validation. Required unless dns_zone_id is set or external_dns_zone is true. Default: \"\"."
  type        = string
  default     = ""
}

# dns_zone_id: "Z1234567890ABC"     # (Optional) Route53 hosted zone ID. Comment out dns_zone_domain when using it. Default: "".
variable "dns_zone_id" {
  description = "(Optional) Route53 hosted zone ID used for certificate validation. Set it instead of dns_zone_domain, not together with it. Default: \"\"."
  type        = string
  default     = ""
}

# private_dns_zone: false           # (Optional) Look up dns_zone_domain as a private zone: true | false. Default: false.
variable "private_dns_zone" {
  description = "(Optional) If true, dns_zone_domain is looked up as a private zone. Default: false."
  type        = bool
  default     = false
}

# external_dns_zone: false          # (Optional) DNS is hosted outside Route53, so create the validation records yourself: true | false. Default: false.
variable "external_dns_zone" {
  description = "(Optional) If true, DNS is hosted outside Route53 and the module creates no validation records. Default: false."
  type        = bool
  default     = false
}

## ACM certificates to create and attach to the listener.
# Each key is a unique certificate name, used in the Name tag.
#
# certificates:                     # (Optional) Map of certificates. Default: {}.
#   main-cert:                      # (Required) Unique certificate name.
#     domain_name: "example.com"    # (Required) Primary domain name.
#     subject_alternative_names:    # (Optional) Additional domain names. Default: [].
#       - "www.example.com"
#     validation_method: "DNS"      # (Optional) Validation method. Only DNS is supported for listener attachment; EMAIL fails at plan time. Default: DNS.
#     key_algorithm: "RSA_2048"     # (Optional) RSA_1024 | RSA_2048 | RSA_3072 | RSA_4096 | EC_prime256v1 | EC_secp384r1 | EC_secp521r1. Default: RSA_2048.
#     validation_option:            # (Optional) Per-domain options that ACM uses only for EMAIL validation. Default: [].
#       - domain_name: "www.example.com" # (Required) Domain name the option applies to.
#         validation_domain: "example.com" # (Required) Parent domain used for validation.
#     listener_port: 443            # (Optional) Listener port, looked up on lb_arn. Default: load_balancer_listener_port.
#     listener_ports:               # (Optional) Several listener ports, looked up on lb_arn. Attaches the certificate to each one and ignores listener_port. Default: [].
#       - 443
#       - 8443
#     listener_arn: "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/1234567890123456" # (Optional) Listener ARN. Remove listener_port when using it. Default: "".
#     tags:                         # (Optional) Extra tags for this certificate. The Name tag is always set by the module. Default: {}.
#       environment: "production"
#     options:                      # (Optional) ACM certificate options. Default: {}.
#       certificate_transparency_logging_preference: true # (Optional) Certificate transparency logging: true | false. Default: true.
variable "certificates" {
  description = "(Optional) Map of ACM certificates to create and attach to the listener, keyed by certificate name. Default: {}."
  type        = any
  default     = {}
}

## Load balancer and default listener.
# The scaffold wires lb_arn from the ALB dependency when alb_enabled is true, and then ignores
# the value set here. Each certificate uses the first setting found in this order: its own
# listener_arn, listener_ports or listener_port, then load_balancer_listener_port, then
# load_balancer_listener_arn.
#
# lb_arn: "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/my-alb/1234567890123456" # (Optional) ALB ARN. Required for any lookup by listener port. Default: "".
variable "lb_arn" {
  description = "(Optional) ARN of the load balancer. Required for any lookup by listener port. Default: \"\"."
  type        = string
  default     = ""
}

# load_balancer_listener_port: 443  # (Optional) Default listener port, looked up on lb_arn. -1 disables the lookup. Default: -1.
variable "load_balancer_listener_port" {
  description = "(Optional) Default listener port, looked up on lb_arn. -1 disables the lookup. Default: -1."
  type        = number
  default     = -1
}

# load_balancer_listener_arn: "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/my-alb/1234567890123456/1234567890123456" # (Optional) Default listener ARN, used when no other listener is set. Default: "".
variable "load_balancer_listener_arn" {
  description = "(Optional) ARN of the default listener, used when no other listener is set. Default: \"\"."
  type        = string
  default     = ""
}

## Cross-account DNS validation.
# Use it when the Route53 zone belongs to another AWS account. The generated terragrunt.hcl
# reads this object to build the aws.cross_account provider, and passes only the enabled
# value to the module.
#
# cross_account:                    # (Optional) Cross-account settings object. Default: disabled.
#   enabled: true                   # (Optional) Create validation records through the cross-account provider: true | false. Default: false.
#   alias: "cross_account"          # (Optional) Alias of the generated AWS provider. Default: "cross_account".
#   region: "us-east-1"             # (Optional) Region of the cross-account provider. Default: default.region from global-inputs.yaml.
#   sts_role_arn: "arn:aws:iam::123456789012:role/dns-role" # (Optional) Role assumed in the DNS account. Default: default.sts_role_arn from global-inputs.yaml.
variable "cross_account" {
  description = "(Optional) If true, validation records are created through the aws.cross_account provider. Default: false."
  type        = bool
  default     = false
  nullable    = false
}
