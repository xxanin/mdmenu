import Foundation

// Default settings; can be overridden by command line.

var topbar: Bool = true // -b option; if false, dmenu appears at bottom
// -fn option overrides fonts; default system font or specified
var fonts: [String] = [
    ".AppleSystemUIFont:size=14"
]
var promptText: String? = nil // -p option; prompt to the left of input field
enum Scheme { case norm, sel, out }
// empty colors array gives a native system colorscheme with transparent background
var colors: [Scheme: (fg: String, bg: String)] = [:]
// var colors: [Scheme: (fg: String, bg: String)] = [
//     .norm: ("#bbbbbb", "#222222"),
//     .sel:  ("#eeeeee", "#005577"),
//     .out:  ("#000000", "#00ffff")
// ]

// -l option; if nonzero, dmenu uses vertical list with given number of lines
var listLines: Int = 0

// Characters not considered part of a word while deleting words
// for example: " /?\"&[]"
var wordDelimiters: String = " "
