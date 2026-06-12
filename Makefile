.PHONY: deps lint check deploy ping vault-edit

deps:            ## Install required Ansible collections
	ansible-galaxy collection install -r requirements.yml

ping:            ## Verify SSH connectivity to the host
	ansible all -m ping

check:           ## Dry-run (no changes applied)
	ansible-playbook site.yml --ask-vault-pass --check --diff

deploy:          ## Provision the host and deploy Marzban
	ansible-playbook site.yml --ask-vault-pass

vault-edit:      ## Edit the encrypted secrets file
	ansible-vault edit group_vars/all/vault.yml

lint:            ## Syntax check the playbook
	ansible-playbook site.yml --syntax-check
