.PHONY: check test package verify
check:
	./check.sh
	$(MAKE) test

test:
	bash Tests/run.sh

package: check
	./package.sh

verify:
	bash Tests/release.sh
