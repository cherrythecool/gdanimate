# GDAnimate

A Godot plugin that adds the `AnimateSymbol2D` node, which lets you play back
Flash / Adobe Animate symbols like an `AnimatedSprite2D`.

## Features

### Format Support
* Spritesheet Atlases
    - Supports Sparrow v1, Sparrow v2, Starling, JSON, and JSON Array (from Flash CS6 at least)
    - Overriding texture
    - Exporting to `SpriteFrames` to use outside of the plugin

* Texture Atlas
    - Animate **2020**+ Atlases
    - [BetterTextureAtlas](https://github.com/Dot-Stuff/BetterTextureAtlas) Atlas support
    - Easy individual symbol playback as well as stage playback
    - Color effects
    - Masking (only one layer deep, may look into nesting in future if Godot makes it easier)
    - Frame labels per symbol (often used in the main symbol, but could *technically* work anywhere)
    - Custom material support for different blend modes (you will have to adapt your shaders to make them work outside of the Mix blend mode)
    - Baked filters (via [BTA](https://github.com/Dot-Stuff/BetterTextureAtlas))
    - Blend modes (via [BTA](https://github.com/Dot-Stuff/BetterTextureAtlas))
    - `Performance` rendering mode for simpler atlases to playback as efficiently as possible (`Full` has been optimized as much as I reasonably can and want to, but sometimes you just don't need any of the extra overhead)

### AnimateSymbol2D features

`AnimateSymbol2D` has plenty of features to try and match the functionality of `AnimatedSprite2D`:

* `centered`, `flip_h`, `flip_v` support (not 100% perfect on Texture Atlases)
* Symbol picker dropdown
* Playing in reverse
* Autoplaying animation on scene load
* Autoplaying frame labels on scene load
* `frame_progress` and signals for animation playback
* Multiple symbol libraries at once in a node (easily switch between with `symbol_library_index`)

### Unsupported features
* Texture Atlas
    - Non-baked filters such as blurs, glows, or even color adjustment
    - Nesting of masks
    - Animate 2018 atlas support (they may work but are untested, if fixes are needed, make an issue please)

## Compatibilty Notes

This plugin was created and designed primarily for use in Godot 4.7 at the time of its creation (and is
developed on the latest stable release of Godot), using versions of Godot before latest stable at each
release is unsupported even if it may work.

### For GDAnimate users before version 1.0

If you were using a previous version (especially one before any of the rewrites) you will have to
replace any old `AnimateSymbol` nodes with the new `AnimateSymbol2D`, ***and if you are confused as to
why your sprite is in the wrong place*** then make sure the symbol you currently have selected is
the **main one of the atlas**, not blank. The blank symbol refers to the stage and accounts automatically
for any stage transform that may have been applied. Previous versions of GDAnimate did not do this
and used the symbol without that transform, so switching to the symbol directly should solve the issue.
You also will need to disable the `centered` property for each `AnimateSymbol2D` since it is the new default.
