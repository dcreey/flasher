# Flasher App

Flasher App is a vibe coded app for learning spanish vocabulary with a particular focus on Mexican idioms, phrases, and terms.

I do not claim to own any of the rights to this app. Anyone can use, re-use, take and modify as they like.

Be my guest.

# Privacy

This app does not collect any information or interact with any external services. Why would it do that? Yuck.

## Spanish checker

The Translate tab and the dictionary search use a small offline rules engine that points out Spanish mistakes. See [docs/spanish-checker/README.md](docs/spanish-checker/README.md) for what it checks, how to test it, and how to add a rule.

## Testing

Two suites: a fast unit suite to run before every push or TestFlight upload (`scripts/test-ci.sh`) and a simulator end-to-end suite to run before releasing to Apple (`scripts/test-integration.sh`). See [docs/TESTING.md](docs/TESTING.md).
