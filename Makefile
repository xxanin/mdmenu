include config.mk

TARGET = build/mdmenu
SOURCES = sources/mdmenu/main.swift sources/mdmenu/config.swift

BINDIR = $(PREFIX)/bin

all: $(TARGET)

sources/mdmenu/config.swift:
	cp sources/mdmenu/config.def.swift sources/mdmenu/config.swift

$(TARGET): $(SOURCES) | build
	swiftc $(SOURCES) -o $(TARGET) -framework AppKit

build:
	mkdir -p build

install: all
	install -d $(DESTDIR)$(PREFIX)/bin
	install -m 755 $(TARGET) $(DESTDIR)$(DESTDIR)$(PREFIX)/bin/mdmenu
	install -m 755 mdmenu_path $(DESTDIR)$(BINDIR)/mdmenu_path
	install -m 755 mdmenu_run $(DESTDIR)$(BINDIR)/mdmenu_run

ifeq ($(SYMLINK_DMENU), 1)
	ln -sf mdmenu $(DESTDIR)$(BINDIR)/dmenu
endif

	install -d $(DESTDIR)$(MANPREFIX)/man1
	sed "s/VERSION/$(VERSION)/g" mdmenu.1 > $(DESTDIR)$(MANPREFIX)/man1/mdmenu.1
	chmod 644 $(DESTDIR)$(MANPREFIX)/man1/mdmenu.1

uninstall:
	rm -f $(DESTDIR)$(BINDIR)/mdmenu \
	      $(DESTDIR)$(BINDIR)/mdmenu_path \
	      $(DESTDIR)$(BINDIR)/mdmenu_run \
	      $(DESTDIR)$(BINDIR)/dmenu \
	      $(DESTDIR)$(MANPREFIX)/man1/mdmenu.1

clean:
	rm -rf build

.PHONY: all clean install uninstall
