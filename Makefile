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

.PHONY: build test app run icon snapshots clean
