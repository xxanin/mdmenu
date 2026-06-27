all: main.swift
	swiftc main.swift -o main -framework AppKit

clean:
	rm main

.PHONY: all library clean
