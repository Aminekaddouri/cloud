.DEFAULT_GOAL := help
INVENTORY ?= inventory.ini
VAULT_ARGS ?= --ask-vault-pass
ANSIBLE_ARGS ?=
PLAYBOOK := playbook.yml

.PHONY: help deps check ping deploy status reboot

help:
	@printf '%s\n' 'make deps    Install Ansible collections' 'make check   Validate playbook syntax' 'make ping    Test SSH and Python connectivity' 'make deploy  Deploy all configured servers' 'make status  Show running containers' 'make reboot  Reboot all configured servers (disruptive)' 'Override INVENTORY or ANSIBLE_ARGS as needed.'

deps:
	ansible-galaxy collection install -r requirements.yml

check:
	ansible-playbook -i "$(INVENTORY)" $(PLAYBOOK) --syntax-check $(VAULT_ARGS) $(ANSIBLE_ARGS)

ping:
	ansible -i "$(INVENTORY)" cloud_servers -m ansible.builtin.ping $(VAULT_ARGS) $(ANSIBLE_ARGS)

deploy:
	ansible-playbook -i "$(INVENTORY)" $(PLAYBOOK) $(VAULT_ARGS) $(ANSIBLE_ARGS)

status:
	ansible -i "$(INVENTORY)" cloud_servers -b -m ansible.builtin.command -a 'docker ps' $(VAULT_ARGS) $(ANSIBLE_ARGS)

reboot:
	ansible -i "$(INVENTORY)" cloud_servers -b -m ansible.builtin.reboot $(VAULT_ARGS) $(ANSIBLE_ARGS)
