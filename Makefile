# Build directly with Xcode's command-line tools. Only the install target launches the app.
PREFIX = org.example
IDENTITY = -
VERSION = 1.0
BUILD = 5
TARGET = 14.0
-include Local.mk

OUT = .build
APP = $(OUT)/MacWidgets.app
EXT = $(APP)/Contents/PlugIns/Widgets.appex
RES = $(EXT)/Contents/Resources
SDK = $(shell xcrun --sdk macosx --show-sdk-path)
TRIPLE = $(shell uname -m)-apple-macosx$(TARGET)
TOOLCHAIN = $(shell xcrun --find swiftc | sed 's|/usr/bin/swiftc$$||')
SWIFT = xcrun swiftc -swift-version 6 -parse-as-library -sdk "$(SDK)" -target $(TRIPLE)
WIDGETS = $(sort $(shell find Widgets -name '*.swift'))
ASSETS = $(wildcard Widgets/*/Trademarks)
PLIST = sed -e 's/@PREFIX@/$(PREFIX)/g' -e 's/@VERSION@/$(VERSION)/g' -e 's/@BUILD@/$(BUILD)/g' -e 's/@TARGET@/$(TARGET)/g'
SIGN = codesign --force --sign "$(IDENTITY)" --timestamp=none
RENDERS ?= $(OUT)/renders

.PHONY: build test render install install-files check-install
build:
	@mkdir -p $(OUT)
	@rm -rf $(APP)
	@mkdir -p $(APP)/Contents/MacOS $(EXT)/Contents/MacOS $(RES)
	@$(PLIST) App/Info.plist > $(APP)/Contents/Info.plist
	@$(PLIST) Widgets/Info.plist > $(EXT)/Contents/Info.plist
	@cp -R $(ASSETS) $(RES)/
	$(SWIFT) -O App/*.swift -o $(APP)/Contents/MacOS/MacWidgets
	@echo '["AppIntent","WidgetConfigurationIntent","AppEnum","DynamicOptionsProvider"]' > $(OUT)/protocols.json
	$(SWIFT) -O -whole-module-optimization -application-extension -Xlinker -e -Xlinker _NSExtensionMain -module-name Widgets \
		-Xfrontend -const-gather-protocols-file -Xfrontend $(OUT)/protocols.json \
		-emit-const-values-path $(OUT)/Widgets.swiftconstvalues \
		$(WIDGETS) -o $(EXT)/Contents/MacOS/Widgets
	@nm -u $(EXT)/Contents/MacOS/Widgets | grep -q '_NSExtensionMain$$'
	@printf '%s\n' $(WIDGETS) > $(OUT)/sources
	@echo $(OUT)/Widgets.swiftconstvalues > $(OUT)/const-list
	@xcrun appintentsmetadataprocessor --module-name Widgets --output $(RES) \
		--toolchain-dir "$(TOOLCHAIN)" --sdk-root "$(SDK)" --platform-family macOS \
		--xcode-version "$$(xcodebuild -version | awk '/Build version/{print $$3}')" \
		--deployment-target $(TARGET) --target-triple $(TRIPLE) \
		--source-file-list $(OUT)/sources --swift-const-vals-list $(OUT)/const-list
	@grep -q 'WidgetConfiguration' $(RES)/Metadata.appintents/extract.actionsdata
	@test "$$(plutil -extract actions.ResetIntent.parameters.0.dynamicOptionsSupport raw $(RES)/Metadata.appintents/extract.actionsdata)" = 1
	@$(SIGN) --entitlements Widgets/Widgets.entitlements $(EXT)
	@$(SIGN) --entitlements App/App.entitlements $(APP)
	@codesign --verify --deep --strict $(APP)
	@echo "Built $(APP)"

# Tests and pictures use only a plain executable, never a second app or extension.
$(OUT)/checks: $(filter-out Widgets/Widgets.swift,$(WIDGETS)) $(wildcard Tests/*.swift) $(wildcard Widgets/*/Trademarks/*.svg) Makefile
	@mkdir -p $(OUT)
	@cp -R $(ASSETS) $(OUT)/
	$(SWIFT) $(filter %.swift,$^) -o $@

test: $(OUT)/checks
	@$(OUT)/checks

render: $(OUT)/checks
	@$(OUT)/checks "$(RENDERS)"

# Never unregister or remove an installed widget. Use one new build number
# for the host and its extension on every in-place update.
INSTALLED = /Applications/MacWidgets.app
PLUGIN = Contents/PlugIns/Widgets.appex
WIDGET_ID = $(PREFIX).MacWidgets.Widgets

install: install-files
	@open -g "$(INSTALLED)"
	@$(MAKE) check-install

install-files:
	@set -eu; \
	dest="$(INSTALLED)"; build=$(BUILD); \
	if [ -L "$$dest" ]; then echo "Refusing to write through a symbolic link."; exit 1; fi; \
	if [ -e "$$dest" ]; then \
		info="$$dest/Contents/Info.plist"; widget="$$dest/$(PLUGIN)/Contents/Info.plist"; \
		if [ "$$(plutil -extract CFBundleIdentifier raw "$$info")" != "$(PREFIX).MacWidgets" ] || \
		   [ "$$(plutil -extract CFBundleIdentifier raw "$$widget")" != "$(WIDGET_ID)" ]; then \
			echo "Different app or widget at $$dest. Left untouched."; exit 1; \
		fi; \
		previous=$$(plutil -extract CFBundleVersion raw "$$info"); \
		[ "$$previous" = "$$(plutil -extract CFBundleVersion raw "$$widget")" ] || \
			{ echo "Installed build numbers do not match."; exit 1; }; \
		if [ "$$previous" -ge "$$build" ]; then build=$$((previous + 1)); fi; \
	fi; \
	$(MAKE) build BUILD="$$build"; \
	ditto "$(APP)" "$$dest"; \
	codesign --verify --deep --strict "$$dest"; \
	echo "Installed Mac Widgets $(VERSION) (build $$build) in $$dest"

check-install:
	@pluginkit -m -v -p com.apple.widgetkit-extension -i "$(WIDGET_ID)" | \
		grep -F "$(INSTALLED)/$(PLUGIN)" || \
		{ echo "Registration not confirmed. Run make check-install again after macOS finishes indexing."; exit 1; }
