## Test environments

* local macOS 27.0.1 (aarch64), R 4.6.0
* GitHub Actions:
    * ubuntu-latest: R-devel, R 4.6.2, R 4.5.3
    * macos-latest: R 4.6.2
    * windows-latest: R 4.6.2
* R-hub, all on R-devel: windows, macos-arm64, linux

## R CMD check results

There were no ERRORs, WARNINGs, or NOTEs.

## Release summary

This is a minor release that fixes defects found in an audit of 3.0.0. Reads
that failed partway lost the results already collected, lookups of more than 50
IDs were sent in one request that YouTube rejects, and counts that YouTube does
not disclose were reported as zero. One function called an address
that does not exist and always failed. It also adds channel lookup by handle.

Two condition classes that were never documented are removed, and one function
now refuses input that YouTube would reject. The NEWS file lists every change.

## Reverse dependencies

One package on CRAN lists tuber: bdpar, which has it in Suggests.
