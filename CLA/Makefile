LUA_FROM_ENV := $(shell sed -n 's/^LUA=//p' .env 2>/dev/null)
LUA ?= $(if $(LUA_FROM_ENV),$(LUA_FROM_ENV),lua)

JOBS = CCLA ICLA
PDFS = $(JOBS:%=%.pdf)
ARCHIVES = $(JOBS:%=%-A2b.pdf)
SOURCES = clauses.tex CLA.tex kernel.lua agreements.lua render.lua

all: digest

fonts:
	@sh fonts/install.sh --check

minim.fmt:
	$(LUA) CLA.lua fmt

LOGO.pdf:
	$(LUA) CLA.lua logo

%.pdf: %.tex $(SOURCES) LOGO.pdf minim.fmt
	$(LUA) CLA.lua build $*

%-A2b.pdf: %.pdf
	$(LUA) CLA.lua archive $*

SHA256SUMS: $(PDFS)
	$(LUA) CLA.lua sums $(PDFS)

VERSIONS: $(PDFS)
	$(LUA) CLA.lua versions $(JOBS)

digest: fonts SHA256SUMS VERSIONS

archival: $(ARCHIVES)
	$(LUA) CLA.lua sums $(PDFS) $(ARCHIVES)

pristine: VERSIONS
	$(LUA) CLA.lua pristine $(JOBS)

reproduce: $(PDFS)
	$(LUA) CLA.lua reproduce $(JOBS)

check:
	$(LUA) CLA.lua check $(JOBS)

gate: digest archival pristine reproduce

filed:
	$(LUA) CLA.lua filed $(ARGS)

fmt:
	$(LUA) CLA.lua fmt

logo:
	$(LUA) CLA.lua logo

clean:
	rm -f $(PDFS) $(ARCHIVES) $(JOBS:%=%.log) $(JOBS:%=%-A2b.log) \
	  $(JOBS:%=%.vh) SHA256SUMS VERSIONS *-qdf.tmp.pdf values.tex \
	  $(JOBS:%=%-filed.pdf) $(JOBS:%=%-filed.log) $(JOBS:%=%-filed.stdout)
	rm -rf .pristine .repro .check

.PHONY: all digest fonts archival pristine reproduce check gate filed fmt logo clean
