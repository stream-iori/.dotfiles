return {
  "ibhagwan/fzf-lua",
  optional = true,
  keys = function(_, keys)
    local swapped = {
      ["<leader>ss"] = "<leader>sS",
      ["<leader>sS"] = "<leader>ss",
    }
    for index, key in ipairs(keys) do
      local lhs = swapped[key[1]]
      if lhs then
        keys[index] = vim.tbl_extend("force", key, { lhs })
      end
    end
    return keys
  end,
}
