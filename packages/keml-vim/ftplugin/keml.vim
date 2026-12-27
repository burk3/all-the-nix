" Kernel mail for git send-email. The filetype is mail.keml, so
" ftplugin/mail.vim has already run. See :help keml.

" git send-email wants LF; a CR makes it switch to quoted-printable.
if &modifiable
  setlocal fileformat=unix fileencoding=utf-8 nobomb
endif

" Quoted code and patches need real tabs.
setlocal noexpandtab tabstop=8 shiftwidth=8 softtabstop=0

" Keeps headers, trailers and reference URLs on one line.
setlocal formatexpr=keml#FormatExpr()

command! -buffer KemlCheck call keml#Check(1)

augroup keml
  autocmd! * <buffer>
  autocmd InsertLeave,TextChanged,BufWritePost <buffer> call keml#Check(0)
augroup END

call keml#Check(0)

let b:undo_ftplugin = get(b:, 'undo_ftplugin', 'setlocal')
      \ . ' | setlocal et< ts< sw< sts< fex<'
      \ . ' | silent! delcommand -buffer KemlCheck'
      \ . ' | execute "autocmd! keml * <buffer>"'
      \ . ' | call keml#Clear()'
