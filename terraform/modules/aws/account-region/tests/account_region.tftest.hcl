mock_provider "aws" {}

run "enable" {
  command = plan

  variables {
    regions = {
      "ap-south-2" = { region_name = "ap-south-2" }
    }
  }

  assert {
    condition     = aws_account_region.this["ap-south-2"].enabled == true
    error_message = "켜기만 한다"
  }
}

run "bad_region_name" {
  command = plan

  variables {
    regions = {
      bad = { region_name = "hyderabad" }
    }
  }

  expect_failures = [var.regions]
}
