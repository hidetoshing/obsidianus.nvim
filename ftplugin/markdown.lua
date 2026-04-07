if vim.bo.buftype ~= "" then
  return
end

if _G.obsidianus_completefunc then
  vim.bo.completefunc = "v:lua.obsidianus_completefunc"
end

vim.opt_local.suffixesadd:append(".md")

local ok, wikilink = pcall(require, "obsidianus.wikilink")
if ok then
  wikilink.setup_buffer(0)
end
