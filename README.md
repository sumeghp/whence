<p align="center"><img src="Assets/AppIcon.png" width="128" alt="Whence icon: a quotation mark with a line beneath it"></p>

<h1 align="center">Whence</h1>

<p align="center"><b>A clipboard for the Mac that remembers where things came from.</b></p>
<p align="center">macOS 14+ · Apple silicon &amp; Intel · Native Swift · Stays on your Mac</p>

Copy a sentence from a web page, a PDF or a document, and Whence keeps it together with its source:
the page's title and address, or the file's name and page number. A week later you can still answer
"where did I read that?"

## Use

| Keys | What they do |
|---|---|
| `⌃⌥C` | Open or close Whence |
| `↑` `↓` | Choose a clip |
| `↩` | Paste the text |
| `⌘↩` | Paste it with its source |
| `⌥↩` | Paste only a rough reference |
| `⌘O` | Open the page, or show the file in Finder |
| `⌘D` | Star a clip, so it's never deleted |
| `⌘⌫` | Delete a clip |

The menu bar icon shows your latest clips too. Click one to paste it, `⌘`-click to add its source, or
`⌥`-click for a reference.

Search finds words in the text, the title, the website and the file name. The menu also has
Pause, how long to keep clips, and Export as Markdown.

## What it can find

| Copied from | Source |
|---|---|
| Chrome, Edge, Brave and similar | Page title and address |
| Safari, Firefox | Page title, and usually the address |
| Preview | File, and the page when Preview shows it in the title |
| Word, TextEdit and other document apps | File, if the app shares it |
| Anything else | The window's title, or just the app |

References are a starting point. The clipboard doesn't know a page's author or year, so check them
before you use them.

## Privacy

- Clips stay on your Mac, in `~/Library/Application Support/Whence`. Whence never goes online.
- Text that password managers mark as secret is skipped, and so is anything copied while a known password manager is in front.
- Private windows are skipped when the browser says so in its window title. Safari may not, so use Pause there.
- Clips are deleted after 90 days unless starred. You can choose 30 days or a year.

## Install

Needs macOS 14 or later, on Apple silicon or Intel.

1. Download [Whence.dmg](https://github.com/sumeghp/whence/releases/latest/download/Whence.dmg), open it and drag Whence into Applications.
2. Open Whence. It isn't notarised by Apple yet, so macOS stops it the first time. Go to
   **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.
3. Allow **Accessibility** when macOS asks. Whence uses it to read window titles and file names, and to
   paste for you. If macOS asks whether Whence may read what you copy from other apps, allow that too.

After an update, macOS may ask for Accessibility again. If it's already on and Whence still can't
paste, turn it off and on.

## Build it yourself

Needs Apple's Command Line Tools.

```sh
./install.sh   # builds and installs into ~/Applications
./test.sh      # runs the tests
./dmg.sh       # makes Whence.dmg for Apple silicon and Intel
```

## Licence

MIT
