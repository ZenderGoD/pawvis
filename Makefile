.PHONY: build release test app run install icon clean

build:
	swift build

release:
	swift build -c release

test:
	swift test

app: release
	./scripts/make_app.sh

run: app
	open "build/Camera Controls.app"

install: app
	-osascript -e 'quit app "Camera Controls"'
	ditto "build/Camera Controls.app" "/Applications/Camera Controls.app"
	open "/Applications/Camera Controls.app"

icon:
	swift scripts/process_claw.swift

clean:
	rm -rf .build build
