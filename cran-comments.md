## Test environments

* local macOS 27.0.1 (aarch64), R 4.6.0
* GitHub Actions:
    * ubuntu-latest: R-devel, R 4.6.2, R 4.5.3
    * macos-latest: R 4.6.2
    * windows-latest: R 4.6.2
* R-hub, all on R-devel: windows, macos-arm64, linux
* win-builder: R-devel, R 4.6.2, R 4.5.3

## R CMD check results

There were no ERRORs, WARNINGs, or NOTEs.

## Release summary

This is a minor release that fixes defects found in an audit of 3.0.0. Reads
that failed partway lost the results already collected, lookups of more than 50
IDs were sent in one request that YouTube rejects, and counts that YouTube does
not disclose were reported as zero. Two functions could not work at all: one
called an address that does not exist, the other used a form of authentication
that YouTube rejects. The release also adds channel lookup by handle.

The breaking changes are small and listed in the NEWS file: two undocumented
condition classes are gone, two arguments that YouTube rejects are gone, and one
function now refuses input that YouTube would reject.

## Reverse dependencies

One package on CRAN lists tuber: bdpar, which has it in Suggests. I ran `R CMD check` on bdpar
3.1.0 with this version of tuber installed: Status OK.
