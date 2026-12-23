# 레코드는 destroy 에서 빠지므로 state 를 잃거나 손으로 만든 같은 이름 레코드가 있을 수 있다.
# 있으면 가져오고 없으면 만든다 (import 블록은 루트에만 둘 수 있어 유닛에 둔다)
data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

data "cloudflare_dns_records" "existing" {
  for_each = var.records

  zone_id   = data.cloudflare_zone.this.id
  name      = { exact = each.value.name }
  type      = each.value.type
  max_items = 1
}

import {
  for_each = { for k, d in data.cloudflare_dns_records.existing : k => one(d.result).id if length(d.result) > 0 }

  to = module.dns_record.cloudflare_dns_record.this[each.key]
  id = "${data.cloudflare_zone.this.id}/${each.value}"
}

module "dns_record" {
  source = "../../../../../../../../modules/cloudflare/dns-record"

  zone_name = var.zone_name
  records   = var.records
}
