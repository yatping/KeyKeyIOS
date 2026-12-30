# KeyKeyIOS developer tasks. Run `make` for the list.
SIMULATOR ?= platform=iOS Simulator,name=iPhone 17
XCODEBUILD = xcodebuild -project KeyKeyIOS.xcodeproj -scheme KeyKey

.DEFAULT_GOAL := help
.PHONY: help bootstrap submodule engine lexicons project build test test-packages test-engine test-app memory lint format clean

help: ## Show this list
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  \033[1m%-15s\033[0m %s\n", $$1, $$2}'

bootstrap: submodule engine project ## Everything needed after a fresh clone
	@echo "Ready. Open KeyKeyIOS.xcodeproj and run the KeyKey scheme."

submodule: ## Fetch the pinned upstream engine (Vendor/KeyKeyMac)
	git submodule update --init --depth 1

engine: ## Build the Rust engine into an XCFramework
	./Scripts/build-engine.sh

lexicons: ## Regenerate the swipe vocabularies
	python3 Scripts/gen-lexicons.py

project: ## Generate KeyKeyIOS.xcodeproj with XcodeGen
	xcodegen generate --quiet

build: project ## Build the app and keyboard for the simulator
	$(XCODEBUILD) -destination '$(SIMULATOR)' -quiet build CODE_SIGNING_ALLOWED=NO

test: test-engine test-packages test-app ## Run every test suite

test-engine: ## Rust: boot the engine against the real lexicon
	# Only our smoke test: upstream's own unit tests assume upstream's crate layout.
	cd Engine && cargo test --release --test smoke

test-packages: ## Swift packages, on the Mac
	swift test --package-path Packages/SwipeTypeKit
	swift test --package-path Packages/KeyKeyCore

test-app: project ## App-hosted tests on the simulator
	$(XCODEBUILD) -destination '$(SIMULATOR)' -quiet test CODE_SIGNING_ALLOWED=NO

memory: ## Peak engine memory for every input method
	./Scripts/measure-memory.sh

lint: ## SwiftLint and SwiftFormat, check only
	swiftformat --lint .
	swiftlint --strict --quiet

format: ## Apply SwiftFormat
	swiftformat .

clean: ## Remove build products
	rm -rf Engine/target Packages/*/.build Packages/KeyKeyCore/Artifacts KeyKeyIOS.xcodeproj build
