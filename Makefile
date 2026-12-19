APP := .build/Herdr Pulse.app

.PHONY: build run test

build:
	swift build -c release
	mkdir -p "$(APP)/Contents/MacOS"
	cp Info.plist "$(APP)/Contents/"
	cp "$$(swift build -c release --show-bin-path)/HerdrPulse" "$(APP)/Contents/MacOS/"
	codesign --force --sign - "$(APP)"

run: build
	open "$(APP)"

test:
	swift test
