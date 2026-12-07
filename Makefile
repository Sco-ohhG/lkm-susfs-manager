VER := $(shell sed -n 's/^version=//p' module/module.prop | head -1)
.PHONY: pack test lint clean
pack:
	bash tools/pack.sh
test:
	bash tools/test.sh
lint:
	shellcheck -s sh module/*.sh module/lib/core/*.sh module/lib/kernel/*.sh module/lib/rules/*.sh module/lib/spoof/*.sh module/lib/pidguard/*.sh module/lib/web/*.sh
clean:
	rm -rf dist
