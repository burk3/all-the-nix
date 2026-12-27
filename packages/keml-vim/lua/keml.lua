-- Shows keml#Problems() as diagnostics.
local M = {}
local ns = vim.api.nvim_create_namespace("keml")
local severity = {
  E = vim.diagnostic.severity.ERROR,
  W = vim.diagnostic.severity.WARN,
  I = vim.diagnostic.severity.INFO,
}

function M.set(buf, problems)
  vim.diagnostic.set(ns, buf, vim.tbl_map(function(p)
    return {
      lnum = p.lnum - 1,
      col = 0,
      severity = severity[p.type],
      message = p.text,
      source = "keml",
    }
  end, problems))
end

return M
