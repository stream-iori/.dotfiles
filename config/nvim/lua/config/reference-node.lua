local M = {}
local ts = vim.treesitter

function M.node_type(node)
  return node and node:type()
end

function M.field(node, key)
  return node and node:field(key)[1]
end

function M.text(node, bufnr)
  if node and not node:missing() and not node:has_error() then
    return ts.get_node_text(node, bufnr)
  end
end

function M.name(node, bufnr)
  return M.text(M.field(node, "name"), bufnr)
end

return M
