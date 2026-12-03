# App icon

A shield holding calm water: a sheltered bay ("vik"), kept safe. Drawn in code by `render-sorvik.swift`,
no outside artwork. To change it, edit the colors or shapes there and render again:

```sh
swiftc -O render-sorvik.swift -o /tmp/render-sorvik
/tmp/render-sorvik ../../Sorvik/Assets.xcassets/AppIcon.appiconset
/tmp/render-sorvik /tmp/icon-preview --preview   # preview-512/64/32.png only
```
