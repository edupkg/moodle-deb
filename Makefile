# Common tasks. Everything runs in Debian containers; the host needs only
# docker, git, curl and make.

WEB ?= nginx
DB  ?= postgresql
MODE ?= dbconfig
PREV ?= 5.3.1

.PHONY: help fetch build lint test test-all build-prev test-upgrade plugins test-plugins new-upstream clean

help:
	@echo "make build                     build packages into dist/"
	@echo "make lint                      run lintian on dist/"
	@echo "make test [WEB=..] [DB=..] [MODE=..]  fresh-install test (nginx|apache2, postgresql|mariadb, dbconfig|manual)"
	@echo "make test-all                  fresh-install tests: 4 combinations with dbconfig, 2 manual"
	@echo "make build-prev [PREV=5.3.1]   build an older release into dist-prev/"
	@echo "make test-upgrade              upgrade dist-prev/ -> dist/, both upgrade modes"
	@echo "make plugins                   build moodle-plugin-* packages into dist/plugins/"
	@echo "make test-plugins              plugin support test (needs network)"
	@echo "make new-upstream              add a changelog entry for a new upstream release"
	@echo "make clean                     remove build/, dist/ and dist-prev/"

fetch:
	scripts/fetch-upstream.sh

build:
	scripts/build.sh

lint:
	scripts/lint.sh

test:
	tests/smoke-test.sh $(WEB) $(DB) $(MODE)

test-all:
	tests/smoke-test.sh nginx postgresql
	tests/smoke-test.sh nginx mariadb
	tests/smoke-test.sh apache2 postgresql
	tests/smoke-test.sh apache2 mariadb
	tests/smoke-test.sh nginx postgresql manual
	tests/smoke-test.sh apache2 mariadb manual

build-prev:
	tests/build-previous.sh $(PREV)

test-upgrade:
	tests/upgrade-test.sh nginx postgresql no
	tests/upgrade-test.sh apache2 mariadb yes

plugins:
	scripts/build-plugin.sh --all

test-plugins:
	tests/plugins-test.sh nginx postgresql
	tests/plugins-test.sh apache2 mariadb

new-upstream:
	@scripts/new-upstream.sh || true

clean:
	rm -rf build dist dist-prev
