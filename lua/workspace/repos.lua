-- Çalışma alanındaki git repoları.
--
-- nvim'in açıldığı klasör (root, ör. ~/projects/linker) bir "çalışma alanı"dır:
-- kendisi bir repo olabilir ya da olmayabilir; doğrudan alt klasörlerindeki her
-- git reposu (linker/linker, linker/linker_mobile, ...) bir alt projedir.
local M = {}

--- nvim'in açıldığı kök klasör. İlk çağrıda sabitlenir; sonradan `:cd` yapılsa da
--- çalışma alanı değişmez.
function M.root()
  if not M._root then
    M._root = vim.fs.normalize(vim.uv.cwd())
  end
  return M._root
end

local function is_repo(dir)
  -- .git klasör (normal repo) ya da dosya (worktree/submodule) olabilir.
  return vim.uv.fs_stat(dir .. "/.git") ~= nil
end

---@class workspace.Repo
---@field name string klasör adı (root için kendi adı)
---@field dir string mutlak yol

--- root (repo ise) ve doğrudan alt klasörlerindeki repolar, ada göre sıralı.
---@return workspace.Repo[]
function M.list()
  local root = M.root()
  local repos = {}
  if is_repo(root) then
    table.insert(repos, { name = vim.fn.fnamemodify(root, ":t"), dir = root })
  end
  local subs = {}
  for name, type in vim.fs.dir(root) do
    if type == "directory" and not name:match("^%.") and is_repo(root .. "/" .. name) then
      table.insert(subs, { name = name, dir = root .. "/" .. name })
    end
  end
  table.sort(subs, function(a, b)
    return a.name < b.name
  end)
  return vim.list_extend(repos, subs)
end

--- Verilen dosya/klasörü içeren repo (çalışma alanındakiler arasından en derin olan).
---@param path? string varsayılan: aktif buffer
---@return workspace.Repo?
function M.find(path)
  path = path or vim.api.nvim_buf_get_name(0)
  if path == "" then
    return nil
  end
  path = vim.fs.normalize(path)
  local best
  for _, repo in ipairs(M.list()) do
    if (path == repo.dir or vim.startswith(path, repo.dir .. "/")) and (not best or #repo.dir > #best.dir) then
      best = repo
    end
  end
  return best
end

return M
