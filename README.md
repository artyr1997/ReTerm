<div align="center">
  <img src="docs/icon.png" width="96" alt="re: term: 火" />
  <h1>re: term</h1>
  <p><em>Talking to the machine in words</em></p>
  <p>A terminal that reads like a conversation.</p>
  <p><a href="https://getrespace.app/download/ReSpace.dmg">Download for Mac</a> · <a href="https://getrespace.app">getrespace.app</a> · <a href="https://ko-fi.com/artursavytskyi">Support</a></p>
</div>

**re: term** is a terminal that reads like a conversation: each command and its answer, one after another, in zsh, in tabs as a browser has them, every tab kept to go on with later. Programs that want the screen or each key (vim, htop, python, ssh) get the whole window.

<p align="center">
  <a href="https://getrespace.app">
    <img src="docs/hero.jpg" alt="re: term: commands on the left, python's answers in the column" width="860">
  </a>
</p>

<details>
  <summary>📸 More pictures</summary>

| Python |
| --- |
| ![python3 in the whole window, keys and all](docs/python.jpg) |

</details>

## What it does

- **Conversation**: Each command and its answer, one after another, read from the top.
- **Tabs**: Each a shell of its own, kept between launches: favourites down the left edge, the others down the right one, a dash each.
- **Commands**: ⌘H lists the tab's commands down its side; a click goes back to one.
- **Full**: FULL (⇧⌘F) gives the terminal the whole window, the buttons gone.
- **Programs**: vim, htop, python, ssh and the like take the whole window, keys and all.

## Part of re: space

re: term is one of five quiet apps for the Mac. Each is fine alone; all five together make one quiet desk.

| | App | |
| :---: | :--- | :--- |
| <img src="https://raw.githubusercontent.com/artyr1997/ReDesk/main/docs/icon.png" width="32" alt="ゑ"> | [**re: desk**](https://github.com/artyr1997/ReDesk) | the desk they live on |
| <img src="https://raw.githubusercontent.com/artyr1997/ReFile/main/docs/icon.png" width="32" alt="土"> | [**re: file**](https://github.com/artyr1997/ReFile) | files, and what is in them |
| <img src="https://raw.githubusercontent.com/artyr1997/ReSurf/main/docs/icon.png" width="32" alt="水"> | [**re: surf**](https://github.com/artyr1997/ReSurf) | a browser that stays out of the way |
| <img src="https://raw.githubusercontent.com/artyr1997/ReTerm/main/docs/icon.png" width="32" alt="火"> | [**re: term**](https://github.com/artyr1997/ReTerm) *(this one)* | a terminal that reads like a conversation |
| <img src="https://raw.githubusercontent.com/artyr1997/ReNote/main/docs/icon.png" width="32" alt="気"> | [**re: note**](https://github.com/artyr1997/ReNote) | notes, in four quiet rooms |

## Install

Download **[ReSpace.dmg](https://getrespace.app/download/ReSpace.dmg)** from [getrespace.app](https://getrespace.app): all five apps, signed and notarized by Apple, so they open without a warning. Open it and drag each app into **Applications**.

Native Swift and AppKit. Runs on **macOS 13 Ventura or later**, on Apple silicon and Intel (one universal app).

## Keys

**Tabs**

| Key | Does |
| :--- | :--- |
| ⌘N | new window |
| ⌘T | new tab |
| ⇧⌘W | close the tab |
| ⇧⌘D | favourite |
| ⇧↑ / ⇧↓ | the tab above / below |
| ⇧← / ⇧→ | the favourites / the other tabs |
| ⌃⇥ | next tab |
| ⇧⌘↑ / ⇧⌘↓ | move the tab |
| ⇧⌘⌫ | delete the tab |
| ⌘H | the tab's commands |
| ⇧⌘F | the whole window |
| ⇧⌘I | info |

**Term**

| Key | Does |
| :--- | :--- |
| ↩ / ⇧↩ | run / new line |
| ↑ / ↓ | the commands before |
| ⇥ | complete |
| ⌃C | stop / clear the line |
| ⌃L | clear the tab |
| ⌃D | end of input |
| ⌃Z | suspend |
| ⌘= / ⌘- / ⌘0 | text size |

With [re: desk](https://github.com/artyr1997/ReDesk) running, every key here can be set to your own in its keys sheet (⌘/).

## Build from source

With Xcode's command-line tools (Swift 5.9 or later) on macOS 13 or later:

```bash
./build.sh             # build/ReTerm.app, universal (arm64 + x86_64)
./build.sh --install   # and into Applications
```

`build/ReTerm.app/Contents/MacOS/ReTerm --render <folder>` draws its views into pictures, from made-up data.

Built with Swift Package Manager ([SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) 1.20.0); `build.sh` makes one universal app of the arm64 and x86_64 builds.

How it is made, in detail: [docs/DETAILS.md](docs/DETAILS.md).

## Support

re: space is made by one person, slowly and with care. If it makes your days a little calmer, you can [buy me a coffee on Ko-fi](https://ko-fi.com/artursavytskyi).

## License

[MIT](LICENSE) © 2026 Artur Savytskyi. Security reports: see [SECURITY.md](SECURITY.md).
