.PHONY: all build packages rootfs iso test verify clean shell deps

all: build

build:
	./build.sh

packages:
	./build.sh packages

rootfs:
	./build.sh rootfs

iso:
	./build.sh iso

test:
	./build.sh test

test-gui:
	./build.sh test-gui

verify:
	./build.sh verify

clean:
	./build.sh clean

shell:
	./build.sh shell

deps:
	./scripts/fetch-components.sh
