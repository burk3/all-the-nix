" Sourced by tests/run.sh in a scratch directory; exits non-zero on failure.
let v:errors = []

function! s:Groups(pattern) abort
  call cursor(1, 1)
  let l:n = search(a:pattern, 'cW')
  call assert_true(l:n > 0, 'not in the file: ' . a:pattern)
  return map(synstack(l:n, col('.')), 'synIDattr(v:val, "name")')
endfunction

function! s:Highlighted(pattern, group) abort
  let l:groups = s:Groups(a:pattern)
  call assert_true(index(l:groups, a:group) >= 0, a:pattern . ' is ' . string(l:groups) . ', not ' . a:group)
endfunction

function! s:Texts() abort
  return map(keml#Problems(), 'v:val.type . v:val.lnum . " " . v:val.text')
endfunction

function! s:Run() abort
  " The user's own defaults must not leak in.
  set expandtab tabstop=2 shiftwidth=2 foldmethod=marker

  edit reply.keml
  call assert_equal('mail.keml', &filetype)
  call assert_equal(['unix', 72, 0, 8], [&fileformat, &textwidth, &expandtab, &tabstop])
  syntax sync fromstart
  call s:Highlighted('^Subject', 'mailSubject')
  call s:Highlighted('\[PATCH', 'kemlPatchTag')
  call s:Highlighted('^On Fri', 'kemlAttribution')
  call s:Highlighted('^> \zsFixes', 'kemlQuotedTrailer')
  call s:Highlighted('^> Fixes: \zs1bda', 'kemlHash')
  call s:Highlighted('^> teardown', 'kemlTitle')
  call s:Highlighted('^> diff', 'kemlQuotedFile')
  call s:Highlighted('^> @@', 'kemlQuotedHunk')
  call s:Highlighted('^> -', 'kemlQuotedRemoved')
  call s:Highlighted('^> +', 'kemlQuotedAdded')
  call s:Highlighted('v7.4-rc1 with', 'kemlVersion')
  call s:Highlighted('CONFIG_DRM', 'kemlConfig')
  call s:Highlighted('msm_dp_enable()', 'kemlFunction')
  call s:Highlighted('^drivers/gpu', 'kemlPath')
  call s:Highlighted('190629f1cdcd', 'kemlHash')
  call s:Highlighted('^Tested-by', 'kemlTrailerKey')
  call s:Highlighted('^Fixes', 'kemlTrailerKey')
  call s:Highlighted('("drm/msm/dp: move link', 'kemlTitle')
  call s:Highlighted('^#regzbot', 'kemlCommand')
  call assert_equal(['I19 git send-email adds this address to Cc (unless suppressed)'], s:Texts())

  " Long headers stay on one line while typing, the body wraps.
  call feedkeys("3GA, Another Person <another.person@example.com>, \"Last, First\" <third@example.org>\<Esc>", 'tx')
  call assert_match('^Cc: list.*third@example.org>$', getline(3))
  call feedkeys('Go' . repeat('word ', 20) . "\<Esc>", 'tx')
  call assert_true(max(map(range(8, line('$')), 'strlen(getline(v:val))')) <= 73)
  call feedkeys("Go\<Tab>x\<Esc>", 'tx')
  call assert_equal("\tx", getline('$'))

  " (An empty line, so autoindent does not carry the tab over.)
  call append('$', '')
  " URLs are never split; trailers and references stay on one line.
  let l:url = 'https://lore.kernel.org/all/20261227160840.260172-1-a@example.com/?q=a,b;c&d=(e)-f!g'
  let l:whole = ['Link: ' . l:url, '[1] ' . l:url,
        \ 'Tested-by: A Person With A Long Name <a.person@example.com> # Some Laptop (UX3607OA)',
        \ 'Fixes: 1bda647ce61b ("drm/msm/dp: move link-level teardown from here to there")']
  for l:line in l:whole
    call feedkeys('Go' . l:line . "\<Esc>", 'tx')
    call assert_equal(l:line, getline('$'))
  endfor
  call feedkeys('Goplease see the discussion that starts at the message ' . l:url . ", then reply\<Esc>", 'tx')
  let l:tail = ['please see the discussion that starts at the message', l:url . ',', 'then reply']
  call assert_equal(l:tail, getline(line('$') - 2, '$'))
  call feedkeys(line('$') - 6 . 'GVGgq', 'tx')
  call assert_equal(l:whole + l:tail, getline(line('$') - 6, '$'))

  " gq folds the list between addresses, and again gives the same result.
  let l:want = ['Cc: list@example.org, Another Person <another.person@example.com>,', ' "Last, First" <third@example.org>']
  call feedkeys('3Ggqq', 'tx')
  call assert_equal(l:want, getline(3, 4))
  call feedkeys('4Ggqq', 'tx')
  call assert_equal(l:want, getline(3, 4))
  call assert_match('^Subject', getline(5))
  call feedkeys('gggqG', 'tx')
  call assert_match('^On Fri', getline(9))
  write

  " A CRLF file is written with LF.
  edit crlf.keml
  write
  call assert_equal(0, len(filter(readfile('crlf.keml', 'b'), 'v:val =~# "\r"')))
  call assert_equal(1, len(keml#Problems()))

  edit bad.keml
  let l:texts = join(s:Texts(), "\n")
  call assert_match('E3 not a header', l:texts)
  call assert_match('E4 no space after the colon', l:texts)
  call assert_match('E1 no To: header', l:texts)
  call assert_match('E1 no Subject: header', l:texts)
  call assert_match('I5 git send-email ignores Date', l:texts)
  call assert_match('W7 non-ASCII', l:texts)
  if has('nvim')
    call assert_equal(len(keml#Problems()), luaeval('#vim.diagnostic.get(0)'))
  else
    KemlCheck
    call assert_equal(6, len(getloclist(0)))
    lclose
  endif

  " Leaving the filetype undoes everything.
  setfiletype text
  set filetype=text
  call assert_equal([1, 2, ''], [&expandtab, &tabstop, &formatexpr])
  call assert_equal(0, exists(':KemlCheck'))
endfunction

try
  call s:Run()
catch
  call add(v:errors, v:throwpoint . ': ' . v:exception)
endtry
if !empty(v:errors)
  call writefile(v:errors, 'errors')
  cquit
endif
qall!
