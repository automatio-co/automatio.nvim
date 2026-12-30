# automatio.nvim

[Automatio](https://automatio.ai) is an AI agent for automation, coding and research. This plugin gives it a task from Neovim, with or without lines of your file, and opens the answer as Markdown in a split.

![A task with selected lines and its answer (sample data)](doc/automatio.png)

## Use

| Command | What it does |
| --- | --- |
| `:Automatio ask compare these three libraries` | Starts a task. You go on working, and the answer opens when it is there. |
| `:'<,'>Automatio ask why is this slow` | The same, and the selected lines go with the task. |
| `:Automatio tasks` | Your newest tasks. The chosen one opens. |
| `:Automatio search neovim treesitter folding` | Searches the web and lists the results. |
| `:Automatio read example.com/article` | Opens the main text of a page as Markdown. |

The agent works in the cloud. A task takes from ten seconds to many minutes, and it goes on when you close Neovim: `:Automatio tasks` has it later. The plugin does not change your files.

## Install

Neovim 0.10 or newer and `curl` are needed. With [lazy.nvim](https://lazy.folke.io):

```lua
{
  'automatio-co/automatio.nvim',
  cmd = 'Automatio',
  opts = {},
  keys = {
    { '<leader>aa', ':Automatio ask<CR>', mode = { 'n', 'x' }, desc = 'Ask Automatio' },
  },
}
```

With the package manager in Neovim 0.12 and newer: `vim.pack.add({ 'https://github.com/automatio-co/automatio.nvim' })`.

## Your API key

1. Sign up at [automatio.ai](https://automatio.ai). It is free and starts with 1,000 credits, with no card.
2. Open [Integrations, API Keys](https://automatio.ai/integrations?tab=api-keys) and press **Generate Key**. Tick **Agent runs** for tasks and **Data tools** for searching and reading pages. **Max credits per job** limits what one task can spend.
3. Put the key into the environment variable `AUTOMATIO_API_KEY`, or let your password manager hand it over:

```lua
opts = { api_key = { 'pass', 'show', 'automatio' } }
```

`:checkhealth automatio` says if everything is in place.

Tasks, searches and page reading use credits. When the free ones are used up, paid plans start at $18 a month ([pricing](https://automatio.ai/pricing)).

## Options

```lua
require('automatio').setup({
  api_key = nil,  -- a string, a command as a list, or a function; default: $AUTOMATIO_API_KEY
  open = 'split', -- 'split', 'vsplit', 'tab' or 'none' (only a message when the answer is there)
})
```

`require('automatio').status()` gives your statusline the number of running tasks. More in `:help automatio`.

## Your data

- The plugin talks to one service, `https://automatio.ai`: your API key with the task, the lines you selected, the search or the web address you typed. Nothing else of your files is sent, and nothing without a command.
- Automatio keeps your tasks and results in your account until you delete them: [privacy policy](https://automatio.ai/privacy), [terms](https://automatio.ai/terms-of-service).
- There is no telemetry. Answers are written by an AI and can be wrong: check them before you rely on them.

## Help

Write to [support@automatio.ai](mailto:support@automatio.ai) or open an issue here. The API is described at [automatio.ai/api-docs](https://automatio.ai/api-docs). Tests: `nvim --clean --headless -l tests/run.lua`. MIT license.
