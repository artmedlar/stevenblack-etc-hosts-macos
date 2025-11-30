# Changelog

All notable changes to this project will be documented in this file.

## [1.0.3] - 2025-11-30

### Added
- Version number printed at script start
- Timestamp and version in /etc/hosts header showing when it was last updated
- Diagnostic output showing PLUS_DIFF and MINUS_DIFF contents for debugging

### Fixed
- **Critical bug fix**: Changed awk pattern matching from regex (`~`) to literal string matching (`index()`) for section markers
  - The markers contain special regex characters like `(`, `)`, `=` that broke pattern matching
  - This caused the managed section to not be extracted, leading to massive MINUS_DIFF and O(n²) grep hang
- Performance improvement: Script now completes in 1-2 seconds instead of hanging indefinitely on subsequent runs

## [1.0.2] - 2025-11-30

### Fixed
- Fixed awk extraction of managed section using `index()` instead of regex matching

## [1.0.1] - 2025-11-30

### Added
- Initial version tracking
- Diagnostic code for debugging diff issues

## [1.0.0] - Initial Release

### Added
- Automatic daily updates via LaunchDaemon
- Unmanaged section for custom host entries
- Managed section tracking with local modifications
- Automatic backups before each update
- DNS cache flushing after updates
