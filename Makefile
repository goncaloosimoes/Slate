.DEFAULT_GOAL := build

build:
	swift build

test:
	swift run SlateTestRunner

app:
	./scripts/build-app.sh release

run: app
	open build/Slate.app

icon:
	./scripts/generate-icon.sh

snapshots:
	swift run SlateSnapshot Artifacts/Snapshots

clean:
	swift package clean
	rm -rf build

clean-db:
	osascript -e 'if application "Slate" is running then tell application "Slate" to quit'
	rm -f "$$HOME/Library/Application Support/Slate/library.sqlite" \
		"$$HOME/Library/Application Support/Slate/library.sqlite-wal" \
		"$$HOME/Library/Application Support/Slate/library.sqlite-shm"
	rm -rf "$$HOME/Library/Application Support/Slate/Attachments"

.PHONY: build test app run icon snapshots clean clean-db
