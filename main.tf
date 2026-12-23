# Copyright (c) HashiCorp, Inc.
# SPDX-License-Identifier: MPL-2.0

data "terraform_remote_state" "myTFstate" {
  backend = "local"

  config = {
    path = "../learn-terraform-data-sources-vpc/terraform.tfstate"
  }
}

provider "aws" {
  region = data.terraform_remote_state.myTFstate.outputs.aws_region
}

resource "random_string" "lb_id" {
  length  = 3
  special = false
}

module "elb_http" {
  source  = "terraform-aws-modules/elb/aws"
  version = "4.0.0"

  # Ensure load balancer name is unique
  name = "lb-${random_string.lb_id.result}-tutorial-example"

  internal = false

  security_groups = data.terraform_remote_state.myTFstate.outputs.lb_security-group_ids
  subnets         = data.terraform_remote_state.myTFstate.outputs.public_subnet_cidr_blocks

  number_of_instances = length(aws_instance.app)
  instances           = aws_instance.app.*.id

  listener = [{
    instance_port     = "80"
    instance_protocol = "HTTP"
    lb_port           = "80"
    lb_protocol       = "HTTP"
  }]

  health_check = {
    target              = "HTTP:80/index.html"
    interval            = 10
    healthy_threshold   = 3
    unhealthy_threshold = 10
    timeout             = 5
  }
}

resource "aws_instance" "app" {
  ami = data.aws_ami.amazon_linux.id

  instance_type = var.instance_type
  count = var.instances_per_subnet * length(data.terraform_remote_state.myTFstate.outputs.private_subnet_ids)
  
  subnet_id              = data.terraform_remote_state.myTFstate.outputs.private_subnets_ids[count.index % 
  length(data.terraform_remote_state.myTFstate.outputs.private_subnets_ids)]
  vpc_security_group_ids = data.terraform_remote_state.myTFstate.outputs.app_security_group_ids

  user_data = <<-EOF
    #!/bin/bash
    sudo yum update -y
    sudo yum install httpd -y
    sudo systemctl enable httpd
    sudo systemctl start httpd
    echo "<html><body><div>Hello, world!</div></body></html>" > /var/www/html/index.html
    EOF
}
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners = ["amazon"]

  filter {
    name = "name"
    values = "ami-0f96abf95aafa8434"
  }
}