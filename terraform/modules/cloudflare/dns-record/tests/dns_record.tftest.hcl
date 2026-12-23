mock_provider "cloudflare" {
  mock_data "cloudflare_zone" {
    defaults = { id = "zone123" }
  }
}

variables {
  zone_name = "plzhans.com"
  records = {
    node = { name = "aps1-001.hvpn.plzhans.com", type = "A", content = "203.0.113.10" }
  }
}

run "record_defaults" {
  command = plan

  assert {
    condition     = cloudflare_dns_record.this["node"].ttl == 60 && cloudflare_dns_record.this["node"].proxied == false
    error_message = "기본 ttl 60, proxied false"
  }
  assert {
    condition     = cloudflare_dns_record.this["node"].name == "aps1-001.hvpn.plzhans.com"
    error_message = "이름은 FQDN 그대로"
  }
  assert {
    condition     = output.zone_id == "zone123"
    error_message = "zone_id 는 zone_name 조회 결과"
  }
}

run "zone_apex_record" {
  command = plan

  variables {
    records = { apex = { name = "plzhans.com", type = "A", content = "203.0.113.10" } }
  }

  assert {
    condition     = cloudflare_dns_record.this["apex"].name == "plzhans.com"
    error_message = "zone 자신도 허용"
  }
}

run "record_outside_zone" {
  command = plan

  variables {
    records = { node = { name = "aps1-001.example.com", type = "A", content = "203.0.113.10" } }
  }

  expect_failures = [var.records]
}

run "record_suffix_only" {
  command = plan

  variables {
    records = { node = { name = "aps1-001.xplzhans.com", type = "A", content = "203.0.113.10" } }
  }

  expect_failures = [var.records]
}

run "duplicate_record" {
  command = plan

  variables {
    records = {
      a = { name = "aps1-001.hvpn.plzhans.com", type = "A", content = "203.0.113.10" }
      b = { name = "aps1-001.hvpn.plzhans.com", type = "A", content = "203.0.113.11" }
    }
  }

  expect_failures = [var.records]
}

run "zone_name_empty" {
  command = plan

  variables {
    zone_name = " "
  }

  expect_failures = [var.zone_name]
}
