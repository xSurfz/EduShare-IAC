terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }

  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_vpc" "default" {
  default = true
}

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

data "aws_subnet" "frontend_subnet" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "availability-zone"
    values = [data.aws_availability_zones.available.names[0]]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

data "aws_subnet" "backend_subnet" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "availability-zone"
    values = [data.aws_availability_zones.available.names[1]]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}


resource "aws_security_group" "frontend_sg" {
  name        = "edushare-frontend-sg"
  description = "Frontend Security Group"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}


resource "aws_security_group" "backend_sg" {
  name        = "edushare-backend-sg"
  description = "Backend Security Group"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port       = 3000
    to_port         = 3000
    protocol        = "tcp"
    security_groups = [aws_security_group.frontend_sg.id]
  }

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}


resource "aws_security_group" "rds_sg" {
  name        = "edushare-rds-sg"
  description = "RDS Security Group"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.backend_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}


data "aws_ami" "ubuntu" {
  most_recent = true

  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}


resource "aws_instance" "backend" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  key_name                    = var.key_name
  associate_public_ip_address = true
  subnet_id = data.aws_subnet.backend_subnet.id

  vpc_security_group_ids = [
    aws_security_group.backend_sg.id
  ]

  user_data = <<-EOF
    #!/bin/bash
    set -e

    apt update -y
    apt install -y curl

    curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
    apt install -y nodejs

    mkdir -p /home/ubuntu/app
    cd /home/ubuntu/app

    npm init -y
    npm install express cors pg

    cat > server.js <<'APP'
    const express = require("express");
    const cors = require("cors");

    const app = express();
    app.use(cors());
    app.use(express.json());

    let courses = [
      { id: 1, name: "Terraform Course" }
    ];

    app.get("/health", (req, res) => {
      res.json({ status: "ok", service: "backend" });
    });

    app.get("/courses", (req, res) => {
      res.json(courses);
    });

    app.post("/courses", (req, res) => {
      const { name } = req.body;

      if (!name) {
        return res.status(400).json({ message: "name is required" });
      }

      const newCourse = {
        id: courses.length + 1,
        name
      };

      courses.push(newCourse);

      res.status(201).json({ message: "created", data: newCourse });
    });

    app.listen(3000, "0.0.0.0", () => {
      console.log("Backend running on 3000");
    });
    APP

    cat > /etc/systemd/system/backend.service <<'SERVICE'
    [Unit]
    Description=EduShare Backend
    After=network.target

    [Service]
    WorkingDirectory=/home/ubuntu/app
    ExecStart=/usr/bin/node server.js
    Restart=always
    User=ubuntu

    [Install]
    WantedBy=multi-user.target
    SERVICE

    systemctl daemon-reload
    systemctl enable backend
    systemctl start backend
  EOF

  tags = {
    Name = "edushare-backend"
  }
}


resource "aws_instance" "frontend" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  key_name                    = var.key_name
  associate_public_ip_address = true
  subnet_id = data.aws_subnet.frontend_subnet.id

  depends_on = [aws_instance.backend]

  vpc_security_group_ids = [
    aws_security_group.frontend_sg.id
  ]

  user_data = <<-EOF
    #!/bin/bash
    set -e

    apt update -y
    apt install -y nginx

    rm -f /var/www/html/index.nginx-debian.html
    rm -f /var/www/html/index.html

    cat > /var/www/html/index.html <<'HTML'
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="UTF-8" />
      <title>EduShare</title>
    </head>
    <body>
      <h1>EduShare Courses</h1>

      <button onclick="loadCourses()">Load Courses</button>

      <ul id="list"></ul>

      <h2>Create Course</h2>
      <input id="name" placeholder="Course name" />
      <button onclick="createCourse()">Create Course</button>

      <script>
        const API_URL = "/api";

        async function loadCourses() {
          const res = await fetch(API_URL + "/courses");
          const data = await res.json();

          document.getElementById("list").innerHTML =
            data.map(c => "<li>" + c.name + "</li>").join("");
        }

        async function createCourse() {
          const name = document.getElementById("name").value;

          if (!name) {
            alert("Please enter a course name");
            return;
          }

          const res = await fetch(API_URL + "/courses", {
            method: "POST",
            headers: {
              "Content-Type": "application/json"
            },
            body: JSON.stringify({ name })
          });

          const data = await res.json();
          console.log("Created:", data);

          document.getElementById("name").value = "";
          loadCourses();
        }

        loadCourses();
      </script>
    </body>
    </html>
    HTML

    cat > /etc/nginx/sites-available/default <<NGINX
    server {
        listen 80 default_server;
        listen [::]:80 default_server;

        server_name _;

        root /var/www/html;
        index index.html;

        location / {
            try_files \$uri \$uri/ /index.html;
        }

        location /api/ {
            proxy_pass http://${aws_instance.backend.private_ip}:3000/;
            proxy_http_version 1.1;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
        }
    }
    NGINX

    nginx -t
    systemctl enable nginx
    systemctl restart nginx
  EOF

  tags = {
    Name = "edushare-frontend"
  }
}



resource "aws_db_instance" "postgres" {
  identifier = "edushare-postgres"

  engine         = "postgres"
  engine_version = "16"

  instance_class = "db.t3.micro"

  allocated_storage = 20

  db_name  = var.db_name
  username = var.db_user
  password = var.db_password

  publicly_accessible = false

  skip_final_snapshot = true

  vpc_security_group_ids = [
    aws_security_group.rds_sg.id
  ]
}