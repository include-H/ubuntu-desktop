#!/usr/bin/env bash
# Build-time installer for rime-ice (雾凇拼音) with Fcitx5 on Ubuntu.
# Run as root inside the image build; the final chown fixes ownership.
set -euo pipefail

RIME_SRC="${RIME_SRC:-/tmp/rime-ice}"
RIME_REPO="${RIME_REPO:-https://github.com/iDvel/rime-ice.git}"
RIME_USER_DIR="${RIME_USER_DIR:-/home/kasm-user/.local/share/fcitx5/rime}"
RIME_DEFAULT_DIR="${RIME_DEFAULT_DIR:-/home/kasm-default-profile/.local/share/fcitx5/rime}"
SHARED_RIME_DIR="${SHARED_RIME_DIR:-/usr/share/rime-data}"

rm -rf "$RIME_SRC"
git clone --depth 1 "$RIME_REPO" "$RIME_SRC"

copy_rime_data() {
  local dest="$1"
  mkdir -p "$dest/build"

  cp -r \
    "$RIME_SRC"/cn_dicts \
    "$RIME_SRC"/en_dicts \
    "$RIME_SRC"/opencc \
    "$RIME_SRC"/lua \
    "$dest"/

  cp \
    "$RIME_SRC"/default.yaml \
    "$RIME_SRC"/squirrel.yaml \
    "$RIME_SRC"/weasel.yaml \
    "$RIME_SRC"/rime_ice.schema.yaml \
    "$RIME_SRC"/rime_ice.dict.yaml \
    "$RIME_SRC"/t9.schema.yaml \
    "$RIME_SRC"/symbols_v.yaml \
    "$RIME_SRC"/symbols_caps_v.yaml \
    "$RIME_SRC"/radical_pinyin.schema.yaml \
    "$RIME_SRC"/radical_pinyin.dict.yaml \
    "$RIME_SRC"/melt_eng.schema.yaml \
    "$RIME_SRC"/melt_eng.dict.yaml \
    "$RIME_SRC"/custom_phrase.txt \
    "$dest"/

  cp "$RIME_SRC"/double_pinyin*.schema.yaml "$dest"/

  cat >"$dest/rime_ice.custom.yaml" <<'YAML'
# 雾凇拼音 · 用户补丁
# 默认开启「平翘舌」模糊音，只开 z/zh、c/ch、s/sh 这一组。
# 其余模糊音（n/l、f/h、an/ang、in/ing…）一律不开。
patch:
  speller/algebra/+:
    - derive/^([zcs])h/$1/          # zh ch sh → z c s（zhang 也能打 zang）
    - derive/^([zcs])([^h])/$1h$2/  # z c s → zh ch sh（zang 也能打 zhang）
YAML

  cat >"$dest/default.custom.yaml" <<'YAML'
# Rime 全局补丁：方案选单里只留雾凇拼音（双拼/九键的 schema 文件仍在目录里）
patch:
  schema_list:
    - schema: rime_ice
YAML
}

copy_rime_data "$RIME_USER_DIR"
copy_rime_data "$RIME_DEFAULT_DIR"

mkdir -p /usr/share/doc/rime-ice
cp "$RIME_SRC/LICENSE" /usr/share/doc/rime-ice/LICENSE
cp "$RIME_SRC/README.md" /usr/share/doc/rime-ice/README.md

# Precompile the dictionaries so the first RDP/Web login is usable immediately.
# If this fails, Fcitx5 will still compile on first activation.
if command -v rime_deployer >/dev/null 2>&1 && [ -d "$SHARED_RIME_DIR" ]; then
  if rime_deployer --build "$RIME_USER_DIR" "$SHARED_RIME_DIR" "$RIME_USER_DIR/build"; then
    cp -a "$RIME_USER_DIR/build/." "$RIME_DEFAULT_DIR/build/"
  else
    echo "warning: rime_deployer failed; Rime will compile on first use" >&2
  fi
fi

rm -rf "$RIME_SRC"
