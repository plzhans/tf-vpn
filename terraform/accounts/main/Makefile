ROOT        := $(abspath $(CURDIR)/../../..)
WORKING_DIR ?= .

.DEFAULT:
	@$(MAKE) --no-print-directory -C $(ROOT) $@ WORKING_DIR=$(abspath $(WORKING_DIR))
