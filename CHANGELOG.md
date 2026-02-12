# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-02-12

### Added

- Initial release with OmniAuth 2.0+ compatibility
- Support for Xero OAuth 2.0 authentication
- Multi-tenant support with automatic tenant discovery via connections endpoint
- OpenID Connect userinfo fetching for user details
- TokenClient class for easy token refresh in Rails apps
- `refresh_token` method with result object pattern
- `token_expired?` helper with configurable buffer
- Comprehensive RSpec test suite
- GitHub Actions CI/CD workflow
