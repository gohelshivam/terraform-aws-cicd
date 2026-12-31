mock_provider "aws" {}
run "exposure" {
  module { source = "./modules/network" }
  command = plan
  variables {
    name        = "shipcheck-tf-lab"
    az          = "ap-south-1a"
    client_cidr = "203.0.113.55/32"
    vpc_cidr    = "10.74.0.0/16"
  }
  assert {
    condition     = length(aws_security_group.web.ingress) == 1 && alltrue([for r in aws_security_group.web.ingress : r.from_port == 80 && r.to_port == 80 && r.protocol == "tcp" && length(r.cidr_blocks) == 1 && contains(r.cidr_blocks, "203.0.113.55/32")])
    error_message = "Allow only HTTP from the reviewer."
  }
  assert {
    condition     = length(aws_security_group.web.egress) == 2 && alltrue([for r in aws_security_group.web.egress : r.from_port == r.to_port && contains([80, 443], r.from_port) && r.protocol == "tcp"])
    error_message = "Outbound access must be limited to web and AWS API ports."
  }
  assert {
    condition     = !aws_subnet.web.map_public_ip_on_launch
    error_message = "Do not give every instance a public IP automatically."
  }
}
run "host" {
  module { source = "./modules/ec2" }
  command = plan
  variables {
    name          = "shipcheck-tf-lab"
    ami           = "ami-0123456789abcdef0"
    profile       = "shipcheck-tf-lab-host"
    disk_gb       = 12
    instance_type = "t3.micro"
    subnet        = "subnet-0123456789abcdef0"
    sg            = "sg-0123456789abcdef0"
    userdata      = "#!/bin/bash\ntrue"
  }
  assert {
    condition     = aws_instance.web.metadata_options[0].http_tokens == "required" && aws_instance.web.root_block_device[0].encrypted
    error_message = "Require IMDSv2 and encrypted storage."
  }
}
