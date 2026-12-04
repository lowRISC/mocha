# Mocha documentation

This directory contains the source for the Mocha documentation book, published
at <https://cosmic-project.lowrisc.org/book/>.

The sources are plain GitHub-flavoured Markdown and render on GitHub without
any special tooling.  The book is built with [mdBook][mdbook]; the only extra
authoring file is `SUMMARY.md`, which controls the page order and sidebar.

## Adding a page

1. Create a Markdown file anywhere under `doc/` (or its subdirectories).
2. Add an entry for it in [`doc/SUMMARY.md`](SUMMARY.md).  A file not listed
   in `SUMMARY.md` does not appear in the book sidebar, though it still renders
   on GitHub.

## Links to files outside `doc/`

Links to code or other files in the repository (`../../hw/...`,
`/hw/vendor/...`) are automatically rewritten to SHA-pinned GitHub URLs at
build time.  Write them as ordinary relative links; do not use absolute GitHub
URLs in the source, because those would pin to a specific commit on GitHub.

## Local preview

**Live reload** (skips link rewriting — links to `hw/` will 404 locally, but are rewritten to GitHub URLs in the full build):

```sh
nix run .#docs-serve
# Open http://localhost:3000
```

**Full build** with link rewriting (output in `book/`):

```sh
nix run .#ci -- docs-build
# Then open book/index.html
```

**Combined site** (book overlaid on the Zola site — requires both repos):

```sh
# In the mocha repo:
nix run .#ci -- docs-build
# In the mocha-site repo, landing/:
zola build
cp -r ../../mocha/book/ public/book/
python3 -m http.server --directory public/
# Open http://localhost:8000
```

[mdbook]: https://rust-lang.github.io/mdBook/
