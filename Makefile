# QuakeLedger: one-command workflows.  `make help` lists them.
SHELL := /bin/bash
VENV  ?= .venv
PY    := $(VENV)/bin/python
DBT   := $(abspath $(VENV))/bin/dbt
ROOT  ?= data
export PYTHONPATH := src
export QL_ROOT    := $(ROOT)
export QL_DB      := $(abspath $(ROOT))/warehouse/quakeledger.duckdb
export DBT_SEND_ANONYMOUS_USAGE_STATS := false

.PHONY: help setup test scorecard demo live gold queries report verify replay bench all clean teardown

help:            ## list targets
	@grep -E '^[a-z_]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*##/ -/' | sort

setup:           ## create the virtualenv and install pinned dependencies
	python3 -m venv $(VENV)
	$(VENV)/bin/pip install --quiet --upgrade pip
	$(VENV)/bin/pip install --quiet -r requirements.txt
	@echo "Setup done. Next: make test"

test:            ## unit tests + failure-injection scenarios (offline, ~5 s)
	$(PY) -m pytest

scorecard:       ## run all failure-injection scenarios and write docs/failure_scorecard.md
	$(PY) -m quakeledger scorecard

demo:            ## offline SIMULATED demo into ./data_demo (no network)
	$(MAKE) --no-print-directory ROOT=data_demo _demo

_demo:
	rm -rf $(ROOT)
	$(PY) -m quakeledger --root $(ROOT) demo

live:            ## REAL USGS data: fetch last 30 days (M2.5+), validate, load, report
	$(PY) -m quakeledger --root $(ROOT) run --days 30 --min-mag 2.5 --update-readme

gold:            ## dbt: build the star schema and run all dbt tests on $(ROOT)
	cd dbt && $(DBT) build --profiles-dir .

queries:         ## SQL (window functions, CTEs, query plan) -> $(ROOT)/report/query_results.md
	$(PY) -m quakeledger --root $(ROOT) queries

report:          ## HTML data-quality report -> $(ROOT)/report/index.html
	$(PY) -m quakeledger --root $(ROOT) report

verify:          ## re-hash the raw archive against its manifest
	$(PY) -m quakeledger --root $(ROOT) verify

replay:          ## rebuild the warehouse from raw files only and compare fingerprints
	$(PY) -m quakeledger --root $(ROOT) replay

bench:           ## CSV vs Parquet vs partitioned Parquet (1M generated rows) -> docs/benchmark.md
	$(PY) scripts/benchmark_formats.py --rows 1000000

all: test scorecard demo   ## tests + scorecard + offline demo, then dbt + queries on the demo data
	$(MAKE) --no-print-directory ROOT=data_demo gold
	$(MAKE) --no-print-directory ROOT=data_demo queries
	$(MAKE) --no-print-directory ROOT=data_demo verify
	$(MAKE) --no-print-directory ROOT=data_demo replay

clean:           ## remove generated data, reports and caches (keeps the virtualenv)
	rm -rf data data_demo dbt/target dbt/logs .pytest_cache docs/failure_scorecard.md
	find . -name __pycache__ -type d -prune -exec rm -rf {} +

teardown: clean  ## clean + remove the virtualenv. Then SHELVE the Jetstream2 instance in Exosphere.
	rm -rf $(VENV)
	@echo "Local files removed. Now shelve/delete the VM in Exosphere so it stops using allocation."
