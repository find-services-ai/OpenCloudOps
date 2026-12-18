# OpenCloudOps
.DEFAULT_GOAL := help
PY ?= python3
PORT ?= 8081
GRAPH ?= reference-web-service
ENV ?= dev

.PHONY: help install test lint demo serve build up down logs trace iac guard clean examples pi-up pi-down pi-smoke

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

install: ## Install the package with every extra, in editable mode
	$(PY) -m pip install -e ".[all]"

test: ## Run the full test suite
	PYTHONPATH=. $(PY) -m pytest tests/ -q

lint: ## Lint
	$(PY) -m ruff check opencloudops tests scripts

examples: ## Regenerate examples/ideas/ from the sibling mcp-idea-publisher checkout
	$(PY) scripts/generate_ideas_examples.py

demo: ## End-to-end walkthrough: ground, guard, repair, emit, observe, chat
	bash scripts/demo.sh

serve: ## Run the API locally
	PYTHONPATH=. $(PY) -m uvicorn opencloudops.api:app --reload --port $(PORT)

guard: ## Run the security baseline against $(GRAPH) in $(ENV)
	PYTHONPATH=. $(PY) -m opencloudops.cli guard $(GRAPH) --env $(ENV)

iac: ## Emit Terraform for $(GRAPH) in $(ENV)
	PYTHONPATH=. $(PY) -m opencloudops.cli iac $(GRAPH) --env $(ENV) --language terraform

build: ## Build the container image
	docker build -t opencloudops:local .

up: ## Bring up the demo stack (service + collector + Jaeger on :16686)
	docker compose up -d --build
	@echo "API     http://localhost:$(PORT)/docs"
	@echo "Traces  http://localhost:16686"

down: ## Tear the demo stack down
	docker compose down -v

logs: ## Tail the audit trail
	PYTHONPATH=. $(PY) -m opencloudops.cli logs --last 40

trace: ## Print spans to the console for one request, without a collector
	OCC_OTEL_CONSOLE=1 PYTHONPATH=. $(PY) -m opencloudops.cli plan $(GRAPH) --env $(ENV)

PI_COMPOSE = docker compose -f docker-compose.yml -f docker-compose.pi.yml

pi-up: ## Raspberry Pi: bring the stack up on 127.0.0.1 with ingest on (needs .env)
	$(PI_COMPOSE) up -d --build
	@echo "Console http://127.0.0.1:$(PORT)/console  (remote: tailscale serve, see docs/DEPLOY_PI.md)"

pi-down: ## Raspberry Pi: stop the stack, keep the event log and memories
	$(PI_COMPOSE) down

pi-smoke: ## Raspberry Pi: check the running stack end to end
	bash scripts/pi_smoke.sh http://127.0.0.1:$(PORT)

clean: ## Remove generated output
	rm -rf out build dist .pytest_cache .ruff_cache
