set nocompatible
filetype on
filetype plugin indent on
syntax enable

set background=dark
colorscheme jay

set number
set cursorline
set tabstop=4
set shiftwidth=4
set softtabstop=4
set expandtab
set showmatch
set laststatus=2
set noshowmode
set updatetime=100
set clipboard=unnamedplus
set incsearch
set hlsearch
set timeoutlen=500

" Leader must be known before plugins load: mappings below and plugin
" defaults (gitgutter hunk keys, ...) are created with it
let g:mapleader = '\'
let g:maplocalleader = '\'

"-------------vim-plug (plugin manager)--------------
call plug#begin('~/.vim/plugged')
    Plug 'junegunn/vim-plug'
    Plug 'tpope/vim-fugitive'
    Plug 'airblade/vim-gitgutter'
    Plug 'preservim/nerdtree'
    Plug 'itchyny/lightline.vim'
    Plug 'Dimercel/todo-vim'
    Plug 'Xuyuanp/nerdtree-git-plugin'
    Plug '907th/vim-auto-save'
    Plug 'terryma/vim-multiple-cursors'
    Plug 'preservim/tagbar'
    Plug 'junegunn/fzf'
    Plug 'junegunn/fzf.vim'
    Plug 'tpope/vim-surround'
    Plug 'liuchengxu/vim-which-key'
    Plug 'vim-test/vim-test'
    Plug 'ojroques/vim-oscyank'
    Plug 'vim-ruby/vim-ruby'
    Plug 'tpope/vim-rails'
    Plug 'tpope/vim-bundler'
    Plug 'slim-template/vim-slim'
    Plug 'prabirshrestha/vim-lsp'
    Plug 'mattn/vim-lsp-settings'
    Plug 'prabirshrestha/asyncomplete.vim'
    Plug 'prabirshrestha/asyncomplete-lsp.vim'
call plug#end()

:autocmd Filetype ruby set softtabstop=2
:autocmd Filetype ruby set sw=2
:autocmd Filetype ruby set ts=2
:autocmd BufNewFile,BufRead *.slim :set filetype=slim

" Maps
" F4: todo list (todo-vim); F5: project-wide TODO search (todo-comments analog)
nmap <F4> :TODOToggle<CR>
nmap <F8> :TagbarToggle<CR>
nmap <C-o> :NERDTreeToggle<CR>
" <C-t> jumps back through the jumplist: <C-o> is taken by NERDTree here,
" mirroring the <C-t> keymap the old neovim config used for the same reason
nnoremap <C-t> <C-o>
nnoremap <silent> <Esc> :nohlsearch<CR>

"-------------fzf (telescope analog: files / grep / buffers / help)--------------
if executable('fzf')
    nmap <C-p> :Files<CR>
    nmap <leader>fb :Buffers<CR>
    nmap <leader>fh :Helptags<CR>
endif
if executable('fzf') && executable('rg')
    nmap <C-w>f :Rg<CR>
    xnoremap <silent> <C-w>f :<C-u>call <SID>rg_visual()<CR>
endif

function! s:rg_visual() abort
    " grep the visual selection: reselect, yank into a register, search literally
    normal! gv"ay
    let query = escape(getreg('a'), '\')
    call fzf#vim#grep(
        \ 'rg --column --line-number --no-heading --color=always --smart-case -- '
        \ . shellescape(query), 1, fzf#vim#with_preview(), 0)
endfunction

"-------------TODO search (todo-comments analog)--------------
if executable('fzf') && executable('rg')
    function! s:todo_search() abort
        call fzf#vim#grep(
            \ 'rg --column --line-number --no-heading --color=always --smart-case -- '
            \ . shellescape('TODO|FIXME|HACK|PERF|NOTE|TEST'), 1,
            \ fzf#vim#with_preview(), 0)
    endfunction
    command! Todo call s:todo_search()
    nmap <F5> :Todo<CR>
endif

"-------------TODO keyword highlighting (todo-comments analog)--------------
" Plain-text via the built-in Todo group — no Nerd Font needed. matchadd()
" is window-local, so re-apply on every window; clear first to stay idempotent.
function! s:todo_highlight() abort
    if exists('w:todo_ids')
        for id in w:todo_ids
            silent! call matchdelete(id)
        endfor
    endif
    let w:todo_ids = []
    for kw in ['TODO', 'FIXME', 'HACK', 'PERF', 'NOTE', 'TEST']
        call add(w:todo_ids, matchadd('Todo', '\<'.kw.'\>'))
    endfor
endfunction
augroup todo_highlight
    autocmd!
    autocmd BufWinEnter,WinEnter * call s:todo_highlight()
augroup END

"-------------git: hunks + diff/history (gitsigns + diffview analog)--------------
nmap ]c <Plug>(GitGutterNextHunk)
nmap [c <Plug>(GitGutterPrevHunk)
nmap <leader>hs <Plug>(GitGutterStageHunk)
nmap <leader>hr <Plug>(GitGutterResetHunk)
nmap <leader>hp <Plug>(GitGutterPreviewHunk)
nmap <leader>hb :Git blame<CR>
" Ensure the current window anchors to a real file: after \gf the quickfix
" window is current and fugitive commands lose their file anchor there
function! s:goto_file_win() abort
    if &buftype ==# 'quickfix'
        wincmd p
    endif
    if &buftype ==# 'quickfix' || empty(expand('%'))
        echohl ErrorMsg
        echom '[vimrc] open a file from a git repo first'
        echohl None
        return 0
    endif
    return 1
endfunction
function! s:git_file_history() abort
    if !s:goto_file_win() | return | endif
    " :Gclog has no -bar — a trailing | would land in its git-log arguments
    tab Gclog! -- %
    copen
endfunction
function! s:git_repo_history() abort
    tab Gclog!
    copen
endfunction
" diffview analog: the status panel lists changed files; inside it `dv`
" opens a vertical diff of the file under the cursor, s/u stage/unstage
nmap <silent> <leader>gd :Git<CR>
nmap <silent> <leader>gf :call <SID>git_file_history()<CR>
nmap <silent> <leader>gF :call <SID>git_repo_history()<CR>

"-------------tests (neotest analog: vim-test)--------------
let g:test#strategy = has('terminal') ? 'terminal' : 'basic'
nmap <silent> <leader>tt :TestNearest<CR>
nmap <silent> <leader>tf :TestFile<CR>
nmap <silent> <leader>ts :TestSuite<CR>
nmap <silent> <leader>to :TestVisit<CR>

"-------------split terminal toggle (toggleterm analog)--------------
function! s:term_toggle() abort
    if exists('t:term_buf') && bufexists(t:term_buf)
        let win = bufwinid(t:term_buf)
        if win != -1
            call win_gotoid(win)
            hide
            return
        endif
        botright 15split
        execute 'buffer' t:term_buf
    else
        botright 15split
        terminal
        let t:term_buf = bufnr('%')
    endif
endfunction
if has('terminal')
    nnoremap <silent> <C-\> :call <SID>term_toggle()<CR>
    " the same key leaves terminal-mode and hides the split
    tnoremap <silent> <C-\> <C-\><C-n>:call <SID>term_toggle()<CR>
endif

"-------------which-key (leader hints)--------------
" Space/Enter/q just close the menu (no red "SPC is undefined" noise);
" Esc is already the default exit key
let g:which_key_exit = ["\<Esc>", ' ', "\<CR>", 'q']
let g:which_key_map = {
    \ 'd': 'diagnostics quickfix',
    \ 'y': 'OSC52 yank',
    \ 'g': { 'name': '+git', 'd': 'changed-files panel', 'f': 'file-history', 'F': 'repo-history' },
    \ 'h': { 'name': '+hunks', 's': 'stage', 'r': 'reset', 'p': 'preview', 'b': 'blame' },
    \ 't': { 'name': '+tests', 't': 'nearest', 'f': 'file', 's': 'suite', 'o': 'open-output' },
    \ 'f': { 'name': '+find', 'b': 'buffers', 'h': 'help-tags' },
    \ }
" Plugin files are sourced only AFTER the whole vimrc finishes (plug#end()
" merely reorganizes the runtimepath), so :WhichKey does not exist while this
" file runs — defer the setup to VimEnter, when the plugin is loaded
function! s:whichkey_setup() abort
    if !exists(':WhichKey')
        return
    endif
    call which_key#register('\', 'g:which_key_map')
    " call which_key#start directly: :WhichKey receives <args> as typed,
    " quotes included — prefix "'\'" matches no mappings and the menu
    " renders empty
    nnoremap <silent> <leader> :<C-u>call which_key#start(0, 0, '\')<CR>
endfunction
augroup whichkey_setup
    autocmd!
    autocmd VimEnter * call s:whichkey_setup()
augroup END

"-------------vim-lsp + vim-lsp-settings (lspconfig + mason analog)--------------
" vim-lsp-settings knows the servers per filetype (ruby-lsp, pyright,
" typescript-language-server, gopls, vue, json, bash, xml, dockerfile,
" docker-compose, ...) and downloads missing binaries on demand into ~/.vim:
" it asks y/n on the first open of such a file, or run
" :LspSettingsInstall <server>. No server = no LSP, the editor still works.

function! s:on_lsp_buffer_enabled() abort
    setlocal omnifunc=lsp#complete
    setlocal signcolumn=yes
    if exists('b:undo_ftplugin')
        let b:undo_ftplugin .= " | setlocal omnifunc<"
    endif
    nmap <buffer> gd <plug>(lsp-definition)
    nmap <buffer> gD <plug>(lsp-declaration)
    nmap <buffer> K <plug>(lsp-hover)
    nmap <buffer> gr <plug>(lsp-references)
    nmap <buffer> <leader>rn <plug>(lsp-rename)
    nmap <buffer> <leader>ca <plug>(lsp-code-action)
endfunction

augroup lsp_install
    au!
    autocmd User lsp_buffer_enabled call s:on_lsp_buffer_enabled()
augroup END

" Diagnostics navigation (global; the plugs stay inert outside LSP buffers)
nmap <silent> ]d <plug>(lsp-next-diagnostic)
nmap <silent> [d <plug>(lsp-previous-diagnostic)
nmap <silent> <leader>d :LspDocumentDiagnostics<CR>

" Completion via asyncomplete-lsp
let g:asyncomplete_auto_popup = 1
let g:asyncomplete_auto_completeopt = 1
set completeopt=menuone,noinsert
imap <c-space> <Plug>(asyncomplete_force_refresh)

"-------------OSC 52 clipboard over SSH (oscyank)--------------
" Mirrors the tmux OSC 52 passthrough in .tmux.conf: explicit yanks reach the
" LOCAL machine clipboard over SSH. Wired only without $DISPLAY, so X11
" sessions keep using the regular clipboard=unnamedplus path.
if empty($DISPLAY)
    nmap <leader>y <Plug>OSCYankOperator
    vmap <leader>y <Plug>OSCYankVisual
endif
