TARGET = build/mdmenu
SOURCES = sources/mdmenu/main.swift sources/mdmenu/config.swift

all: $(TARGET)

sources/mdmenu/config.swift:
	cp sources/mdmenu/config.def.swift sources/mdmenu/config.swift

$(TARGET): $(SOURCES) | build
	swiftc $(SOURCES) -o $(TARGET) -framework AppKit

build:
	mkdir -p build

clean:
	rm -rf build

.PHONY: all clean
