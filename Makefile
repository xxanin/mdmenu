all: main.swift config.swift
	swiftc main.swift config.swift -o main -framework AppKit

clean:
	rm -f main

.PHONY: all clean
