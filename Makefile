# Gemini - shortcuts for scripts/runner.py (Git Bash / WSL / macOS / Linux).
ifeq ($(OS),Windows_NT)
    PYTHON ?= python
else
    PYTHON ?= python3
endif
RUN = $(PYTHON) scripts/runner.py

.PHONY: help install demo start stop restart status logs build serve test clean deploy

help:
	@echo "make install   Install Python + npm packages and migrate the database"
	@echo "make demo      Create the demo business (demo / demo1234)"
	@echo "make start     Start development servers (http://localhost:3100)"
	@echo "make stop      Stop development servers"
	@echo "make status    Show server status"
	@echo "make logs      Show recent server logs"
	@echo "make build     Build the production web app"
	@echo "make serve     Run the production server (http://localhost:8100)"
	@echo "make test      Run all tests"
	@echo "make clean     Remove logs, pid files and caches"
	@echo "make deploy    Install, build and restart the live systemd services"

install:
	$(RUN) install
demo:
	$(RUN) demo
start:
	$(RUN) start
stop:
	$(RUN) stop
restart:
	$(RUN) restart
status:
	$(RUN) status
logs:
	$(RUN) logs
build:
	$(RUN) build
serve:
	$(RUN) serve
test:
	$(RUN) test
clean:
	$(RUN) clean

# Redeploy the live app on this server: systemd units gemini + gemini-whatsapp
# (nginx-box proxies gemini.purnakrupa.com to 127.0.0.1:8100 / 192.168.2.156:8100).
SERVICES ?= gemini-whatsapp gemini
deploy:
	$(RUN) install
	$(RUN) build
	cd backend && venv/bin/python manage.py collectstatic --noinput
	systemctl restart $(SERVICES)
	@sleep 3
	@systemctl is-active $(SERVICES)
	@curl -fsS -o /dev/null -w "Health check: HTTP %{http_code}\n" http://127.0.0.1:8100/
