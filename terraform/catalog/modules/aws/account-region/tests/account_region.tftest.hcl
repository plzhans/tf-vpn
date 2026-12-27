mock_provider "aws" {
  mock_data "aws_regions" {
    defaults = { names = ["ap-south-2"] }
  }
}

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

run "not_opt_in" {
  command = plan

  variables {
    regions = {
      "ap-south-1" = { region_name = "ap-south-1" }
    }
  }

  assert {
    condition     = length(aws_account_region.this) == 0
    error_message = "opt-in 리전이 아니면 건드리지 않는다"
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
