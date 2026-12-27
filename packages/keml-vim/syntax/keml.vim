" Kernel mail additions. The syntax is mail.keml, so syntax/mail.vim has
" already run (and set b:current_syntax).

let s:cpo_save = &cpo
set cpo&vim

syn case match

syn cluster kemlQuoted contains=mailQuoted1,mailQuoted2,mailQuoted3,mailQuoted4,mailQuoted5,mailQuoted6

" Inline references, in the body and in quotes.
syn match kemlHash     "\v<%(\x*\d)@=[0-9a-f]{12,40}>" contains=@NoSpell containedin=@kemlQuoted
syn match kemlTitle    "\v%(<[0-9a-f]{8,40}\_s+%(\> ?)*)@<=\(\"\_.{-1,200}\"\)" contains=@NoSpell containedin=@kemlQuoted
syn match kemlVersion  "\v<v\d+\.\d+%(\.\d+)?%(-rc\d+)?>" contains=@NoSpell containedin=@kemlQuoted
syn match kemlConfig   "\v<CONFIG_[A-Z0-9_]+>" contains=@NoSpell containedin=@kemlQuoted
syn match kemlFunction "\v<\h\w*\(\)" contains=@NoSpell containedin=@kemlQuoted
syn match kemlPath     "\v<%(arch|block|crypto|Documentation|drivers|fs|include|init|io_uring|ipc|kernel|lib|mm|net|rust|samples|scripts|security|sound|tools|usr|virt)/[A-Za-z0-9_./,+-]*[A-Za-z0-9_]" contains=@NoSpell containedin=@kemlQuoted

" Trailers. Unquoted ones stand out: git send-email adds their address to Cc.
syn match kemlTrailer "\v^\u[A-Za-z]*%(-[A-Za-z]+)*-by:\s.*$" contains=kemlTrailerKey,mailEmail,mailURL,@NoSpell
syn match kemlTrailer "\v^%(Fixes|Link|Closes|Cc|Tested-on|Change-Id|Message-ID|Base-commit|base-commit):\s.*$" contains=kemlTrailerKey,kemlHash,kemlTitle,mailEmail,mailURL,@NoSpell
syn match kemlTrailerKey "\v^\u?[A-Za-z-]+:" contained contains=@NoSpell
syn match kemlQuotedTrailer "\v^%(\> ?)+\zs%(\u[A-Za-z]*%(-[A-Za-z]+)*-by|Fixes|Link|Closes|Cc|Tested-on|Message-ID):" contained containedin=@kemlQuoted contains=@NoSpell

" [PATCH v2 3/9] and friends in the subject.
syn match kemlPatchTag "\v\[[^]]*%(PATCH|RFC|GIT PULL|REGRESSION|BUG)[^]]*\]" contained containedin=mailSubject contains=@NoSpell

" 'On <date>, <who> wrote:' above a quote.
syn match kemlAttribution "\v^%(\> ?)*%(On|Am|Le) .*%(\n%(\> ?)*\S.*)?%(wrote|writes):$" contains=mailEmail,@NoSpell containedin=@kemlQuoted

" Bot commands, the cut below a commit message, scissors.
syn match kemlCommand  "\v^#%(regzbot|syz)>.*$" contains=mailURL,mailEmail,@NoSpell
syn match kemlCut      "^---$"
syn match kemlScissors "\v^%([- ]*%(\>8|8\<|\>\%|\%\<)[- ]*)+$" contains=@NoSpell

" Patches: a whole diff in the body, or one quoted for review.
let s:current = get(b:, 'current_syntax', 'mail')
unlet! b:current_syntax
syn include @kemlDiff syntax/diff.vim
let b:current_syntax = s:current
syn region kemlDiff start="^diff --git " end="^-- \=$"me=s-1 contains=@kemlDiff,@NoSpell keepend

syn region kemlQuotedDiff start="^> \=\%(diff --git \|@@ -\d\)" end="^>\@!"me=s-1 end="^> \=-- \=$"me=s-1 contained containedin=mailQuoted1 contains=kemlQuotedAdded,kemlQuotedRemoved,kemlQuotedHunk,kemlQuotedFile,@NoSpell keepend
syn match kemlQuotedAdded   "^> \=+.*$" contained
syn match kemlQuotedRemoved "^> \=-.*$" contained
syn match kemlQuotedHunk    "^> \=@@ -\d.*$" contained
syn match kemlQuotedFile    "^> \=\%(diff --git \|index \x\|--- \|+++ \).*$" contained
" A reply in the middle of a patch ends the region above; '+<Tab>' is still code.
syn match kemlQuotedAdded   "^> \=+\t.*$" contained containedin=mailQuoted1
syn match kemlQuotedRemoved "^> \=-\t.*$" contained containedin=mailQuoted1

hi def link kemlHash          Number
hi def link kemlTitle         String
hi def link kemlVersion       Constant
hi def link kemlConfig        Macro
hi def link kemlFunction      Function
hi def link kemlPath          Directory
hi def link kemlTrailerKey    Keyword
hi def link kemlQuotedTrailer Type
hi def link kemlPatchTag      Special
hi def link kemlAttribution   Comment
hi def link kemlCommand       PreProc
hi def link kemlCut           Delimiter
hi def link kemlScissors      Delimiter
hi def link kemlQuotedAdded   diffAdded
hi def link kemlQuotedRemoved diffRemoved
hi def link kemlQuotedHunk    diffLine
hi def link kemlQuotedFile    diffFile

let &cpo = s:cpo_save
unlet s:cpo_save s:current
