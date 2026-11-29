// Indico image for platform deployment
packer {
  required_plugins {
    docker = {
      source = "github.com/hashicorp/docker"
      version = "~> 1"
    }
  }
}
variable "base_image" {
  description = "Base image used to build the indico image. See https://docs.getindico.io/en/latest/installation/production/deb/"
  default = "ubuntu:24.04"
}
variable "ghcr_token" {
  type = string
  sensitive = true
  description = "Path on your Vault to the Github container registry token used to authenticate to the registry. Should be passed as environment variable PKR_VAR_ghcr_token."
}

source "docker" "indico-base-amd64" {
  image = var.base_image
  commit = true
  # platform = "linux/amd64" #linux/arm64
  changes = [
    "ENTRYPOINT /bin/bash",
    "USER indico",
    "WORKDIR /opt/indico"
  ]
}
build {
  sources = ["source.docker.indico-base-amd64"]

  # Add mise
  provisioner "shell" {
    inline = [
      "apt update -qq",
      "apt install -yy -qq extrepo",
      "extrepo enable mise",
      "apt update -qq",
      "apt install -y mise",
    ]
  }

  # Provide the Mise configuration file
  provisioner "file" {
    source = "mise.indico.toml"
    destination = "/mise.toml"
  }
  # And the application dependencies
  provisioner "file" {
    source = "requirements.txt"
    destination = "/requirements.txt"
  }

  # Bootstrap the machine
  provisioner "shell" {
    inline = [
      "mise trust",
      "mise bootstrap",
      "mise bootstrap packages apply",
      "mise tasks run install"
    ]
  }

  provisioner "shell" {
    inline = ["mise doctor"]
  }
  post-processor "docker-tag" {
    only = ["source.docker.indico-base-amd64"]
    repository = "ghcr.io/hashi-at-home/indico"
    tags = ["latest-amd64"]
  }

  post-processors {
    post-processor "docker-push" {
      login = true
      login_server = "ghcr.io"
      login_username = "brucellino"
      login_password = var.ghcr_token
    }
  }
}
