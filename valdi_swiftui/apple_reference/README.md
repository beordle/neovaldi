# What Apple's SwiftUI makes of the specimens

`Sources/Specimens` has pages of common apps, written in documented SwiftUI only. The same files are compiled twice: with Apple's
SwiftUI on a Mac, and with this one for the web. What differs is ours to correct.

On a Mac with Xcode 26 or later and a simulator of an iPhone with iOS 26 or later:

```sh
bash valdi_swiftui/apple_reference/shoot.sh
```

It compiles the pages, opens each in the simulator, light and dark, takes its picture and asks where the marked views lie.
`apple_reference/build/apple_reference_*.zip` has it all. Nothing has to be signed or opened in Xcode. Behind page ids only those are done.

Then, where the web build is served:

```sh
node valdi_swiftui/tools/compare_specimens.mjs http://localhost:8791 <shots> --out <dir>
```

`report.txt` lists each view that lies half a point or more from where Apple puts it, and `pairs/` shows both pictures and their difference.
Pictures of Apple's system do not belong in the repository.
