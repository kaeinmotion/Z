# Editor support and GitHub discovery

The [VS Code extension](../editors/vscode/package.json) provides local syntax
highlighting for z files. Open `editors/vscode` in VS Code and press F5 to
launch an Extension Development Host. Open a `.z` file in that window.
The TextMate grammar lives in
[`z.tmLanguage.json`](../editors/vscode/syntaxes/z.tmLanguage.json).

## GitHub language statistics

GitHub uses [Linguist](https://github.com/github-linguist/linguist) for language
statistics and highlighting. The z language is not yet registered. A repository
attribute cannot register a new language or enable GitHub's language filter.

Linguist's [contribution requirements](https://github.com/github-linguist/linguist/blob/main/CONTRIBUTING.md#language-extension-and-filename-usage-requirements)
currently call for at least 2,000 indexed files per extension in the past year
for extensions commonly used more than once per repository. Results must exclude
forks and show a reasonable distribution across independent repositories.
Maintainers may discount the language owner's repositories.

Search for [z source using alloc_i64](https://github.com/search?q=%22alloc_i64%22+path%3A%2F%5C.z%24%2F&type=code)
to find examples. This query is a starting point for inspection, not a count of
qualifying files. Real adoption in independent projects is needed.

## Preparing a Linguist contribution

1. Choose an explicit license for the grammar and samples that permits
   redistribution under Linguist's requirements. Publish the grammar in a
   public repository suitable for Linguist's grammar importer.
2. Follow the [adding a language guide](https://github.com/github-linguist/linguist/blob/main/CONTRIBUTING.md#adding-a-language)
   to add the language entry, grammar and representative licensed samples.
3. Include the required GitHub search evidence and complete the upstream PR
   template. After acceptance, GitHub must deploy the Linguist update before
   the language appears in repository statistics and language search.

Repository topics and the description already describe z's purpose. Use the
[z-language topic](https://github.com/topics/z-language) to find related
projects. Encourage independent, useful z projects and contributions.
