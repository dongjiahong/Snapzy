.DEFAULT_GOAL := help

APP_NAME        := Snapzy
PBXPROJ         := Snapzy.xcodeproj/project.pbxproj
DIST_DIR        := dist
INSTALL_DIR     := /Applications
DERIVED_DATA    := .build/xcode-derived-data
CONFIG          ?= Release
SIGN            ?=

APP_VERSION     := $(shell grep -m1 'MARKETING_VERSION' $(PBXPROJ) | sed 's/.*= //; s/;.*//' | tr -d ' ')
BUILD_NUMBER    := $(shell grep -m1 'CURRENT_PROJECT_VERSION' $(PBXPROJ) | sed 's/.*= //; s/;.*//' | tr -d ' ')
LATEST_TAG      := $(shell git tag --sort=-v:refname 2>/dev/null | head -n 1)
GIT_COMMIT      := $(shell git rev-parse --short HEAD 2>/dev/null || echo "unknown")
GIT_BRANCH      := $(shell git branch --show-current 2>/dev/null || echo "unknown")

SIGN_FLAG       := $(if $(filter ad-hoc,$(SIGN)),--ad-hoc,$(if $(filter unsigned,$(SIGN)),--unsigned,$(if $(filter signed,$(SIGN)),--signed,)))
RELEASE_VERSION := $(or $(v),$(VERSION))

.PHONY: help version build build-debug run logs test package install clean release release-dry-run

help: ## 显示所有可用命令与说明
	@echo "$(APP_NAME) Makefile 命令列表："
	@echo ""
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z0-9_-]+:.*##/ { printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo ""
	@echo "常用示例："
	@echo "  make version                  查看当前应用版本与已发版版本"
	@echo "  make build                    构建 Release 版 $(APP_NAME).app 到 $(DIST_DIR)/"
	@echo "  make build SIGN=ad-hoc        使用 ad-hoc 签名构建"
	@echo "  make install                  安装到 $(INSTALL_DIR)/$(APP_NAME).app（已匹配版本时免重编）"
	@echo "  make release                  按当前版本 ($(APP_VERSION)) 打包并发布到 GitHub Release"
	@echo "  make release v=1.33.0         升级版本号为 1.33.0，提交、打 tag 并发布到 GitHub Release"
	@echo "  make release-dry-run          仅本地打包验证，不推送也不发版"

version: ## 查看当前应用版本、构建号与最新发版版本
	@echo "App Version:    $(APP_VERSION) (build $(BUILD_NUMBER))"
	@echo "Latest Tag:     $(if $(LATEST_TAG),$(LATEST_TAG),none)"
	@echo "Git Commit:     $(GIT_COMMIT) ($(GIT_BRANCH))"
	@if command -v gh >/dev/null 2>&1; then \
		gh_ver=$$(gh release view --json tagName -q '.tagName' 2>/dev/null || true); \
		if [ -n "$$gh_ver" ]; then \
			echo "GitHub Release: $$gh_ver"; \
		else \
			echo "GitHub Release: (none or unavailable)"; \
		fi; \
	fi

build: ## 构建 Release 版 .app 到 dist/（支持 CONFIG=Debug SIGN=ad-hoc）
	@./scripts/build_and_copy.sh --configuration $(CONFIG) --output $(DIST_DIR) $(SIGN_FLAG)

build-debug: ## 构建 Debug 版 .app 到 dist/
	@./scripts/build_and_copy.sh --configuration Debug --output $(DIST_DIR) $(SIGN_FLAG)

run: ## 构建并运行 Snapzy（Debug）
	@./scripts/build_and_run.sh

logs: ## 运行并实时查看 Snapzy 日志
	@./scripts/build_and_run.sh --logs

test: ## 运行单元测试
	@./scripts/run-tests.sh

package: ## 构建并打包 .dmg、.zip 与 SHA256SUMS.txt 到 dist/
	@./scripts/release.sh --dry-run --allow-dirty $(SIGN_FLAG)

install: ## 安装 Release 版到 /Applications（若 dist/ 中已有同版本包则直接安装）
	@set -e; \
	app="$(DIST_DIR)/$(APP_NAME).app"; \
	need_build=1; \
	if [ -d "$$app" ]; then \
		built_ver=$$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$$app/Contents/Info.plist" 2>/dev/null || true); \
		built_num=$$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$$app/Contents/Info.plist" 2>/dev/null || true); \
		if [ "$$built_ver" = "$(APP_VERSION)" ] && [ "$$built_num" = "$(BUILD_NUMBER)" ]; then \
			echo "发现已构建的同版本包 ($$built_ver build $$built_num)，跳过重编直接安装..."; \
			need_build=0; \
		fi; \
	fi; \
	if [ "$$need_build" -eq 1 ]; then \
		./scripts/build_and_copy.sh --configuration Release --output $(DIST_DIR) $(SIGN_FLAG); \
	fi; \
	if pgrep -x "$(APP_NAME)" >/dev/null 2>&1; then \
		echo "停止正在运行的 $(APP_NAME)..."; \
		pkill -x "$(APP_NAME)" || true; \
		sleep 0.5; \
	fi; \
	rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"; \
	/usr/bin/ditto "$$app" "$(INSTALL_DIR)/$(APP_NAME).app"; \
	echo "已安装到 $(INSTALL_DIR)/$(APP_NAME).app"

clean: ## 清理 dist/ 与本地 Xcode DerivedData 构建缓存
	@rm -rf "$(DIST_DIR)" "$(DERIVED_DATA)"
	@echo "已清理 $(DIST_DIR)/ 和 $(DERIVED_DATA)"

release: ## 打包并发布到 GitHub Release（可选 v=X.Y.Z 自动升级版本）
	@./scripts/release.sh $(SIGN_FLAG) $(RELEASE_VERSION)

release-dry-run: ## 试运行发版流程（本地构建并打 dmg/zip，不打 tag 不上传）
	@./scripts/release.sh --dry-run --allow-dirty $(SIGN_FLAG) $(RELEASE_VERSION)
