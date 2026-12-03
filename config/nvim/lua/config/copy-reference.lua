local M = {}
local ts = vim.treesitter

local syntax = require("config.reference-node")
local node_type, field, text, name = syntax.node_type, syntax.field, syntax.text, syntax.name

local function file_path(bufnr)
  local filename = vim.api.nvim_buf_get_name(bufnr)
  if filename ~= "" and vim.bo[bufnr].buftype == "" then
    local root = vim.fs.root(vim.fs.dirname(filename), ".git") or LazyVim.root({ buf = bufnr })
    return vim.fs.relpath(root, filename) or filename
  end
end

local ts_named = {
  abstract_class_declaration = true,
  class_declaration = true,
  function_declaration = true,
  generator_function_declaration = true,
  interface_declaration = true,
  internal_module = true,
}

local ts_members = {
  abstract_method_signature = true,
  method_definition = true,
  method_signature = true,
  property_signature = true,
  public_field_definition = true,
}

local function typescript_name(node, bufnr, has_symbol)
  local kind = node_type(node)
  if ts_named[kind] then
    return name(node, bufnr)
  elseif ts_members[kind] then
    local body = node_type(node:parent())
    local member = field(node, "name")
    if (body == "class_body" or body == "interface_body") and node_type(member) ~= "computed_property_name" then
      return text(member, bufnr)
    end
  elseif kind == "variable_declarator" and node_type(field(node, "value")) == "arrow_function" then
    local binding = field(node, "name")
    if node_type(binding) == "identifier" then
      return text(binding, bufnr)
    end
  elseif not has_symbol and kind == "export_statement" then
    return typescript_name(field(node, "declaration"), bufnr, false)
  elseif not has_symbol and (kind == "lexical_declaration" or kind == "variable_declaration") then
    local binding
    for child in node:iter_children() do
      if child:type() == "variable_declarator" then
        if binding then
          return
        end
        binding = child
      end
    end
    return typescript_name(binding, bufnr, false)
  end
end

local function python_class_method(node)
  local parent = node:parent()
  if node_type(parent) == "decorated_definition" then
    parent = parent:parent()
  end
  return node_type(parent) == "block" and node_type(parent:parent()) == "class_definition"
end

local function python_name(node, bufnr, has_symbol)
  local kind = node_type(node)
  if kind == "class_definition" or kind == "function_definition" then
    return name(node, bufnr)
  elseif not has_symbol and kind == "decorated_definition" then
    return name(field(node, "definition"), bufnr)
  elseif kind == "assignment" and node_type(node:parent()) == "expression_statement" then
    local block = node:parent():parent()
    if node_type(block) ~= "block" then
      return
    end
    local owner = block:parent()
    local lhs = field(node, "left")
    if node_type(owner) == "class_definition" and node_type(lhs) == "identifier" then
      return text(lhs, bufnr)
    elseif
      node_type(owner) == "function_definition"
      and name(owner, bufnr) == "__init__"
      and python_class_method(owner)
      and node_type(lhs) == "attribute"
    then
      local parameters = field(owner, "parameters")
      local receiver = parameters and parameters:named_child(0)
      if node_type(receiver) == "typed_parameter" then
        receiver = receiver:named_child(0)
      end
      local object = field(lhs, "object")
      if node_type(object) == "identifier" and text(object, bufnr) == "self" and text(receiver, bufnr) == "self" then
        return text(field(lhs, "attribute"), bufnr), owner
      end
    end
  end
end

local rust_named = {
  enum_item = true,
  enum_variant = true,
  field_declaration = true,
  function_item = true,
  function_signature_item = true,
  mod_item = true,
  struct_item = true,
  trait_item = true,
}

local function rust_name(node, bufnr, has_symbol)
  local kind = node:type()
  if rust_named[kind] then
    return name(node, bufnr)
  elseif has_symbol and kind == "impl_item" then
    local type_name = text(field(node, "type"), bufnr)
    local trait = field(node, "trait")
    if trait then
      local trait_name = text(trait, bufnr)
      return type_name and trait_name and "<" .. type_name .. " as " .. trait_name .. ">" or nil
    end
    return type_name
  end
end

local languages = {
  java = { resolver = "config.java.reference" },
  python = { name = python_name, separator = "." },
  rust = { name = rust_name, separator = "::" },
  tsx = { name = typescript_name, separator = "." },
  typescript = { name = typescript_name, separator = "." },
}

local function scoped_reference(node, bufnr, language)
  local parts = {}
  while node do
    local segment, skip = language.name(node, bufnr, #parts > 0)
    if segment then
      parts[#parts + 1] = segment
    end
    node = (skip or node):parent()
  end
  if #parts > 0 then
    return table.concat(vim.fn.reverse(parts), language.separator)
  end
end

function M.reference(bufnr, position)
  if vim.api.nvim_buf_get_name(bufnr) == "" or vim.bo[bufnr].buftype ~= "" then
    return nil, "Current buffer has no file path"
  end
  local lang = ts.language.get_lang(vim.bo[bufnr].filetype)
  local language = languages[lang]
  if not language then
    return nil, "Copy Reference does not support this filetype"
  end

  local parser = ts.get_parser(bufnr, lang)
  if not parser then
    return nil, "No Tree-sitter parser for " .. lang
  end
  parser:parse()
  local node = ts.get_node({ bufnr = bufnr, lang = lang, pos = position })
  if node then
    if language.resolver then
      local reference, reason = require(language.resolver).resolve(node, bufnr)
      if reference or reason then
        return reference, reason
      end
    else
      local symbol = scoped_reference(node, bufnr, language)
      if symbol then
        return file_path(bufnr) .. "#" .. symbol
      end
    end
  end
  return nil, "No named declaration at the cursor"
end

local function copy(value, description)
  vim.fn.setreg("+", value, "v")
  vim.notify("Copied " .. description .. ": " .. value)
end

function M.copy_symbol()
  local bufnr = vim.api.nvim_get_current_buf()
  local position = vim.api.nvim_win_get_cursor(0)
  local reference, reason = M.reference(bufnr, { position[1] - 1, position[2] })
  if reference then
    copy(reference, "reference")
  else
    if vim.api.nvim_buf_get_name(bufnr) ~= "" and vim.bo[bufnr].buftype == "" then
      reason = reason .. "; use <leader>fY to copy the file path"
    end
    vim.notify(reason, vim.log.levels.WARN)
  end
end

local path_resolvers = {
  java = "config.java.dependency-path",
}

function M.copy_path()
  local bufnr = vim.api.nvim_get_current_buf()
  local resolver = path_resolvers[vim.bo[bufnr].filetype]
  if resolver then
    local path = require(resolver).resolve(vim.api.nvim_buf_get_name(bufnr))
    if path then
      copy(path, "dependency path")
      return
    end
  end

  local path = file_path(bufnr)
  if path then
    copy(path, "relative path")
  else
    vim.notify("Current buffer has no file path", vim.log.levels.WARN)
  end
end

return M
