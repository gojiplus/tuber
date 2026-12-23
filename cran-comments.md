## Release summary

Version 4.0.0 aligns search and list requests with YouTube defaults. Search
includes videos, channels and playlists without a language preference.
NEWS gives the call that reproduces the prior search behavior. Uploads
default to private to prevent accidental publication. The package also
adds optional asynchronous polling for video and caption processing.

## Local checks

R CMD check --as-cran on macOS 27.0.1 (arm64) with R 4.6.0 completed with
0 errors, 0 warnings and 0 notes. Live tests require explicit opt-in.

## Reverse dependencies

CRAN bdpar 3.1.0 passed R CMD check with both tuber 3.1.0 and 4.0.0.
Its optional YouTube integration calls get_comments(), which is absent
from both versions. The checks do not exercise that live integration.
