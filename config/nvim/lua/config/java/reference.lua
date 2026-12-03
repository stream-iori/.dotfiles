local M = {}
local syntax = require("config.reference-node")
local node_type, field, text, name = syntax.node_type, syntax.field, syntax.text, syntax.name

local java_types = {
  annotation_type_declaration = true,
  class_declaration = true,
  enum_declaration = true,
  interface_declaration = true,
  record_declaration = true,
}

local java_methods = {
  compact_constructor_declaration = true,
  constructor_declaration = true,
  method_declaration = true,
}

local java_bodies = {
  annotation_type_body = true,
  class_body = true,
  enum_body = true,
  interface_body = true,
}

local function java_owner(node)
  local body = node:parent()
  if node_type(body) == "enum_body_declarations" then
    body = body:parent()
  end
  return java_bodies[node_type(body)] and body:parent()
end

local function java_package_name(node, bufnr)
  if node_type(node) == "scoped_identifier" then
    local scope = java_package_name(field(node, "scope"), bufnr)
    local segment = name(node, bufnr)
    return scope and segment and scope .. "." .. segment or nil
  end
  return text(node, bufnr)
end

local function java_class_name(node, bufnr)
  local parts = {}
  while java_types[node_type(node)] do
    local segment = name(node, bufnr)
    if not segment then
      return
    end
    parts[#parts + 1] = segment

    local parent = node:parent()
    if node_type(parent) == "program" then
      for child in parent:iter_children() do
        if child:type() == "package_declaration" then
          for package_child in child:iter_children() do
            local kind = package_child:type()
            if kind == "identifier" or kind == "scoped_identifier" then
              local package_name = java_package_name(package_child, bufnr)
              if not package_name then
                return
              end
              parts[#parts + 1] = package_name
              break
            end
          end
          break
        end
      end
      return table.concat(vim.fn.reverse(parts), ".")
    end
    node = java_owner(node)
  end
end

local function java_signature(node, owner, bufnr)
  local parameters = field(node, "parameters")
  if node:type() == "compact_constructor_declaration" then
    parameters = field(owner, "parameters")
  end
  if not parameters then
    return
  end

  local types = {}
  for parameter in parameters:iter_children() do
    local kind = parameter:type()
    if kind == "formal_parameter" or kind == "spread_parameter" then
      local type_node = field(parameter, "type")
      if kind == "spread_parameter" then
        for child in parameter:iter_children() do
          if child:named() and not child:extra() and child:type() ~= "modifiers" then
            type_node = child
            break
          end
        end
      end
      local type_name = text(type_node, bufnr)
      if not type_name then
        return
      end
      local dimensions = text(field(parameter, "dimensions"), bufnr) or ""
      local suffix = kind == "spread_parameter" and "..." or dimensions
      types[#types + 1] = (type_name .. suffix):gsub("%s+", " ")
    end
  end
  return "(" .. table.concat(types, ", ") .. ")"
end

local function java_member_name(node, member, bufnr)
  local owner = java_owner(node)
  local class = java_class_name(owner, bufnr)
  if not class or not member then
    return
  end
  local kind = node:type()
  if java_methods[kind] then
    for sibling in node:parent():iter_children() do
      local sibling_kind = sibling:type()
      if
        java_methods[sibling_kind]
        and (kind == "method_declaration") == (sibling_kind == "method_declaration")
        and not sibling:equal(node)
        and name(sibling, bufnr) == member
      then
        local signature = java_signature(node, owner, bufnr)
        return signature and class .. "#" .. member .. signature or nil
      end
    end
  end
  return class .. "#" .. member
end

function M.resolve(node, bufnr)
  local child
  while node do
    local kind = node:type()
    if java_types[kind] then
      return java_class_name(node, bufnr)
    elseif java_methods[kind] or kind == "enum_constant" or kind == "annotation_type_element_declaration" then
      return java_member_name(node, name(node, bufnr), bufnr)
    elseif kind == "field_declaration" or kind == "constant_declaration" then
      if node_type(child) ~= "variable_declarator" then
        local declarators = node:field("declarator")
        if #declarators > 1 then
          return nil, "Move the cursor onto a specific field"
        end
        child = declarators[1]
      end
      return java_member_name(node, name(child, bufnr), bufnr)
    end
    child, node = node, node:parent()
  end
end

return M
