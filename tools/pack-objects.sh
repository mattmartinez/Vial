#!/bin/sh
# Blood runs this as its C compiler to build the recorder on a Mac. macOS has no linker for Linux
# programs, so the link step packs the objects, and each machine links them itself.
case $1 in
	@*) xargs /usr/bin/tar --no-mac-metadata --no-xattrs --uid 0 --gid 0 --uname '' --gname '' -s '|.*/||' -chf "$3" < "${1#@}" ;;
	*) exec clang "$@" ;;
esac
