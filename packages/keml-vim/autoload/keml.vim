" Helpers for the keml filetype. The checks mirror how git send-email parses
" a message (pre_process_file, unfold_headers in git-send-email.perl).

" Line number of the blank line that ends the headers (last line + 1 if none).
function! keml#HeaderEnd() abort
  let l:n = 1
  while l:n <= line('$') && getline(l:n) !~# '^\s*$'
    let l:n += 1
  endwhile
  return l:n
endfunction

" Body lines that must stay on one line: trailers, a list or reference item
" that is one URL ("[1] https://..."), bot commands, the --- cut.
function! s:Unbreakable(line) abort
  return a:line =~# '\v^(\> ?)*%(\u[A-Za-z]*%(-[A-Za-z]+)*-by|Fixes|Link|Closes|Cc|Tested-on|Change-Id|Message-ID|[Bb]ase-commit): '
        \ || a:line =~# '\v^\s*%(\> ?)*%([-*]|\[\d+\]:?|\d+[.)])\s+\a+://\S*$'
        \ || a:line =~# '\v^%(#%(regzbot|syz)>|---$)'
endfunction

" Split an address list on commas outside double quotes.
function! s:SplitAddresses(text) abort
  let l:out = []
  let l:cur = ''
  let l:quoted = 0
  for l:c in split(a:text, '\zs')
    if l:c ==# '"'
      let l:quoted = !l:quoted
    endif
    if l:c ==# ',' && !l:quoted
      call add(l:out, trim(l:cur))
      let l:cur = ''
    else
      let l:cur .= l:c
    endif
  endfor
  call add(l:out, trim(l:cur))
  return filter(l:out, 'v:val !=# ""')
endfunction

function! s:FoldAddressHeader(lines) abort
  let l:text = join(map(copy(a:lines), 'trim(v:val)'), ' ')
  let l:key = matchstr(l:text, '^[-A-Za-z]\+:')
  let l:width = &textwidth > 0 ? &textwidth : 72
  let l:out = []
  let l:cur = l:key
  let l:addresses = s:SplitAddresses(l:text[len(l:key):])
  for l:i in range(len(l:addresses))
    let l:item = l:addresses[l:i] . (l:i < len(l:addresses) - 1 ? ',' : '')
    if l:cur !=# l:key && strdisplaywidth(l:cur . ' ' . l:item) > l:width
      call add(l:out, l:cur)
      let l:cur = ''
    endif
    let l:cur .= ' ' . l:item
  endfor
  return add(l:out, l:cur)
endfunction

" gq in the body: Vim's own formatting, but around the unbreakable lines.
function! s:FormatBody(first, last) abort
  let l:lines = getline(a:first, a:last)
  if match(map(copy(l:lines), 's:Unbreakable(v:val)'), '1') < 0
    return 1
  endif
  let l:tail = line('$') - a:last
  let l:save = &l:formatexpr
  setlocal formatexpr=
  try
    " Bottom up, so the line numbers above stay valid.
    let l:to = a:last
    while l:to >= a:first
      if s:Unbreakable(getline(l:to))
        let l:to -= 1
        continue
      endif
      let l:from = l:to
      while l:from > a:first && !s:Unbreakable(getline(l:from - 1))
        let l:from -= 1
      endwhile
      execute 'keepjumps normal! ' . l:from . 'GV' . l:to . 'Ggq'
      let l:to = l:from - 1
    endwhile
  finally
    let &l:formatexpr = l:save
  endtry
  call cursor(line('$') - l:tail, 1)
  return 0
endfunction

" 'formatexpr'. While typing (insert mode): 0 keeps the line whole, 1 lets Vim
" wrap it; headers and unbreakable lines are kept whole.
" gq: To/Cc/Bcc are folded between addresses, with the leading space git needs;
" other headers are left alone; for the body see s:FormatBody().
function! keml#FormatExpr() abort
  let l:end = keml#HeaderEnd()
  if mode() =~# '[iR]'
    return v:lnum >= l:end && !s:Unbreakable(getline(v:lnum) . v:char)
  endif
  if v:lnum >= l:end
    return s:FormatBody(v:lnum, v:lnum + v:count - 1)
  endif
  let l:last = min([v:lnum + v:count - 1, l:end - 1])
  let l:start = v:lnum
  while l:start > 1 && getline(l:start) =~# '^\s'
    let l:start -= 1
  endwhile
  while l:last + 1 < l:end && getline(l:last + 1) =~# '^\s'
    let l:last += 1
  endwhile

  let l:new = []
  let l:n = l:start
  while l:n <= l:last
    let l:field = [getline(l:n)]
    let l:n += 1
    while l:n <= l:last && getline(l:n) =~# '^\s'
      call add(l:field, getline(l:n))
      let l:n += 1
    endwhile
    let l:new += l:field[0] =~? '^\(to\|cc\|bcc\):' ? s:FoldAddressHeader(l:field) : l:field
  endwhile

  let l:old = l:last - l:start + 1
  if getline(l:start, l:last) !=# l:new
    call append(l:last, l:new)
    silent execute l:start . ',' . l:last . 'delete _'
  endif
  call cursor(l:start + len(l:new) - 1, 1)
  return 0
endfunction

" Problems in the current buffer: a list of {lnum, type (E, W or I), text}.
function! keml#Problems() abort
  let l:out = []
  let l:end = keml#HeaderEnd()
  let l:head = {}
  let l:key = ''

  for l:n in range(1, l:end - 1)
    let l:line = getline(l:n)
    if l:n == 1 && l:line =~# '^From '
      continue
    elseif l:line =~# '^\s'
      if l:key !=# ''
        let l:head[l:key].text .= ' ' . trim(l:line)
      endif
    elseif l:line =~# '^[-A-Za-z]\+:\(\s\|$\)'
      let l:key = tolower(matchstr(l:line, '^[-A-Za-z]\+'))
      let l:head[l:key] = {'lnum': l:n, 'text': trim(matchstr(l:line, ':\zs.*'))}
    elseif l:line =~# '^[-A-Za-z]\+:'
      call add(l:out, {'lnum': l:n, 'type': 'E', 'text': 'no space after the colon: git send-email ignores this header'})
      let l:key = ''
    else
      call add(l:out, {'lnum': l:n, 'type': 'E', 'text': 'not a header: git send-email drops this line (a folded line starts with a space)'})
    endif
  endfor

  for l:want in ['From', 'To', 'Subject']
    let l:h = get(l:head, tolower(l:want), {'lnum': 1, 'text': ''})
    if l:h.text ==# ''
      call add(l:out, {'lnum': l:h.lnum, 'type': 'E', 'text': 'no ' . l:want . ': header'})
    endif
  endfor
  if get(get(l:head, 'subject', {}), 'text', '') =~? '^re:'
    for l:want in ['In-Reply-To', 'References']
      if get(get(l:head, tolower(l:want), {}), 'text', '') ==# ''
        call add(l:out, {'lnum': l:head.subject.lnum, 'type': 'W', 'text': 'a reply without ' . l:want . ': will not thread properly'})
      endif
    endfor
  endif
  if has_key(l:head, 'date')
    call add(l:out, {'lnum': l:head.date.lnum, 'type': 'I', 'text': 'git send-email ignores Date: and uses the time of sending'})
  endif

  let l:charset = has_key(l:head, 'content-type')
  for l:n in range(1, line('$'))
    let l:line = getline(l:n)
    if l:line =~# '\r'
      call add(l:out, {'lnum': l:n, 'type': 'E', 'text': 'carriage return: git send-email will send quoted-printable'})
    endif
    if !l:charset && l:line =~# '[^\x00-\x7F]' && (l:n > l:end || l:line =~? '^subject:')
      call add(l:out, {'lnum': l:n, 'type': 'W', 'text': 'non-ASCII text without a Content-Type: header: git send-email will ask for the charset'})
      let l:charset = 1
    endif
    if l:n > l:end
      if strlen(l:line) > 998
        call add(l:out, {'lnum': l:n, 'type': 'W', 'text': 'over 998 bytes: git send-email will send quoted-printable'})
      endif
      if l:line =~? '^\([a-z][a-z-]*-by\|cc\): .*\(.@.\|<.\+>\)'
        call add(l:out, {'lnum': l:n, 'type': 'I', 'text': 'git send-email adds this address to Cc (unless suppressed)'})
      endif
    endif
  endfor
  return sort(l:out, {a, b -> a.lnum - b.lnum})
endfunction

" Neovim: diagnostics. Vim: the location list, only when asked (:KemlCheck).
function! keml#Check(verbose) abort
  let l:problems = keml#Problems()
  if has('nvim')
    call luaeval('require("keml").set(_A[1], _A[2])', [bufnr('%'), l:problems])
  elseif a:verbose
    call setloclist(0, map(copy(l:problems), 'extend({"bufnr": bufnr("%")}, v:val)'))
    execute empty(l:problems) ? 'lclose' : 'lopen'
  endif
  if a:verbose
    let l:bad = len(filter(copy(l:problems), 'v:val.type !=# "I"'))
    echo printf('keml: %d problem(s), %d note(s)', l:bad, len(l:problems) - l:bad)
  endif
endfunction

function! keml#Clear() abort
  if has('nvim')
    call luaeval('require("keml").set(_A, {})', bufnr('%'))
  endif
endfunction
