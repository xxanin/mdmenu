# mdmenu - macOS dmenu

**mdmenu** is a native, dynamic menu for macOS.

The purpose of this program is to serve as a drop-in replacement for [dmenu](https://tools.suckless.org/dmenu/) on macOS, allowing you to use existing Linux dmenu scripts on a Mac without modification.

Unable to find a decent macOS replacement that respected all the original behaviors, keybinds, and flags, I decided to write a faithful reimplementation myself. mdmenu implements standard dmenu features including tokenized matching, asynchronous stdin reading, and core shortcuts.

## Installation

Install mdmenu to your system by running:

    sudo make clean install

By default, a `dmenu` symlink is created pointing to `mdmenu`. This can be disabled by setting `SYMLINK_DMENU = 0` in `config.mk`.

## Configuration

The configuration of mdmenu is done by editing `sources/mdmenu/config.swift` and (re)compiling the source code. See `config.def.swift` for the default values.

Like the original dmenu, mdmenu is designed to be easily customized. If you have different UI preferences or need additional behavior, modify the source code to suit your needs. If you make changes that could benefit others, consider sharing them as a patch.

## Usage

See the **mdmenu(1)** manual page for details on supported flags and keybindings.
