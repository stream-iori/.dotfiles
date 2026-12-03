local M = {}

local function handle_fields(handle)
  local offset = 1
  return function()
    local parts = {}
    while offset <= #handle do
      local pos = handle:find("[\\=/`<(']", offset)
      if not pos then
        parts[#parts + 1] = handle:sub(offset)
        offset = #handle + 1
        break
      end

      parts[#parts + 1] = handle:sub(offset, pos - 1)
      local delimiter = handle:sub(pos, pos)
      offset = pos + 1
      if delimiter == "\\" then
        if offset > #handle then
          return
        end
        parts[#parts + 1] = handle:sub(offset, offset)
        offset = offset + 1
      else
        if delimiter == "=" and handle:sub(offset, offset) == "/" then
          delimiter = "=/"
          offset = offset + 1
        end
        return table.concat(parts), delimiter
      end
    end
    return table.concat(parts)
  end
end

local function parse_uri(uri)
  local query = uri:match("^jdt://contents/[^?#]*%?([^#]+)")
  if not query then
    return
  end
  -- Modular class handles omit the class name; JDT LS sends it separately.
  local raw_handle, element = query:match("^(.-)&element=(.+)$")
  local handle = vim.uri_decode(raw_handle or query)
  if handle:sub(1, 1) ~= "=" or handle:find("[%z\r\n]") then
    return
  end

  local next_field = handle_fields(handle:sub(2))
  local project, delimiter = next_field()
  if not project or project == "" or delimiter ~= "/" then
    return
  end

  local archive, module
  archive, delimiter = next_field()
  if not archive or archive == "" then
    return
  end
  if delimiter == "`" then
    module, delimiter = next_field()
  end

  local attributes = {}
  -- A classpath attribute is serialized as =/key=/value=/.
  while delimiter == "=/" do
    local key, key_end = next_field()
    local value, value_end = next_field()
    if not key or key == "" or key_end ~= "=/" or value_end ~= "=/" then
      return
    end
    attributes[key] = value
    local gap
    gap, delimiter = next_field()
    if gap ~= "" then
      return
    end
  end
  if delimiter ~= "<" then
    return
  end

  local package_name, class_kind = next_field()
  if not package_name or (class_kind ~= "(" and class_kind ~= "'") then
    return
  end

  local class, class_end = next_field()
  if class_kind == "'" then
    if class ~= "" or not element or vim.uri_decode(element) ~= "module-info.class" then
      return
    end
    class = "module-info.class"
  end
  if class_end or not class or not class:match("^[^/\\]+%.class$") or package_name:find("[/\\]") then
    return
  end

  local entry = package_name == "" and class or package_name:gsub("%.", "/") .. "/" .. class
  return archive, entry, module, attributes
end

local function coordinates(group, artifact, version)
  local function valid(part)
    return part and part:match("^[^:%s/\\]+$")
  end

  if valid(group) and valid(artifact) and valid(version) then
    return table.concat({ group, artifact, version }, ":")
  end
end

local function repository_coordinates(archive)
  local relative = vim.fs.relpath(vim.fn.expand("~/.m2/repository"), archive)
  if not relative then
    return
  end
  local group, artifact, version, filename = relative:match("^(.+)/([^/]+)/([^/]+)/([^/]+)%.jar$")
  if not group then
    return
  end

  local stem = artifact .. "-" .. version
  if filename == stem or vim.startswith(filename, stem .. "-") then
    return coordinates(group:gsub("/", "."), artifact, version)
  end
end

local function unzip(option, archive, entry)
  local ok, process = pcall(vim.system, { "unzip", option, archive, entry }, { text = true, timeout = 500 })
  if ok then
    local result = process:wait()
    if result.code == 0 then
      return result.stdout
    end
  end
end

local function embedded_coordinates(archive)
  local matches = unzip("-Z1", archive, "META-INF/maven/*/*/pom.properties")
  local entry = matches and vim.trim(matches)
  local group, artifact
  if entry then
    group, artifact = entry:match("^META%-INF/maven/([%w._-]+)/([%w._-]+)/pom%.properties$")
  end
  if not group then
    return
  end

  local properties = unzip("-p", archive, entry)
  if not properties then
    return
  end
  local values = {}
  for line in properties:gmatch("[^\r\n]+") do
    local key, value = line:match("^%s*(%a+)%s*=%s*(.-)%s*$")
    if key then
      values[key] = value
    end
  end

  local version = values.version
  if not version or values.groupId ~= group or values.artifactId ~= artifact then
    return
  end
  if vim.fs.basename(archive) == artifact .. "-" .. version .. ".jar" then
    return coordinates(group, artifact, version)
  end
end

function M.resolve(uri)
  if not vim.startswith(uri, "jdt://") then
    return
  end

  local archive, entry, module, attributes = parse_uri(uri)
  if not archive then
    return uri
  end
  if module then
    return module:match("^[%w._]+$") and "jrt:/" .. module .. "/" .. entry or uri
  end

  if not archive:match("%.jar$") or not (archive:match("^/") or archive:match("^%a:[/\\]")) then
    return uri
  end
  local stat = vim.uv.fs_stat(archive)
  if not stat or stat.type ~= "file" then
    return uri
  end

  local path = archive .. "!/" .. entry
  local gav = coordinates(attributes["maven.groupId"], attributes["maven.artifactId"], attributes["maven.version"])
    or repository_coordinates(archive)
    or embedded_coordinates(archive)
  return gav and path .. "\n" .. gav or path
end

return M
