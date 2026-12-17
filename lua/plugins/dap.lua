return {
  {
    "mfussenegger/nvim-dap",
    recommended = true,
    desc = "Debugging support",
    dependencies = {
      "rcarriga/nvim-dap-ui",
      {
        "theHamsta/nvim-dap-virtual-text",
        opts = {},
      },
    },
    config = function()
      local dap = require("dap")

      -- ${workspaceRoot}, ${workspaceFolder}, ${workspaceFolderBasename} değişkenlerini
      -- (anahtar ve değerlerde, iç içe) verilen köke göre açar.
      local function expand_workspace_vars(val, root)
        if type(val) == "string" then
          val = val:gsub("%${workspaceRoot}", root)
          val = val:gsub("%${workspaceFolder}", root)
          val = val:gsub("%${workspaceFolderBasename}", vim.fn.fnamemodify(root, ":t"))
          return val
        elseif type(val) == "table" then
          local res = {}
          for k, v in pairs(val) do
            res[expand_workspace_vars(k, root)] = expand_workspace_vars(v, root)
          end
          return res
        end
        return val
      end

      local function project_root(bufnr)
        -- LazyVim.root önbelleği buffer numarasına göre tutar; 0 verilmemeli.
        if not bufnr or bufnr == 0 then
          bufnr = vim.api.nvim_get_current_buf()
        end
        return (LazyVim and LazyVim.root and LazyVim.root({ buf = bufnr })) or vim.uv.cwd()
      end

      -- KEY=VALUE satırlarından oluşan .env dosyasını okur (yorum/boş satır, export,
      -- tırnaklı değerler desteklenir).
      local function read_env_file(path)
        local env = {}
        if vim.fn.filereadable(path) == 0 then
          vim.notify("envFile not found: " .. path, vim.log.levels.WARN, { title = "DAP" })
          return env
        end
        for line in io.lines(path) do
          local key, value = line:match("^%s*export%s+([%w_]+)%s*=%s*(.-)%s*$")
          if not key then
            key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
          end
          if key then
            local quoted = value:match('^"(.*)"$') or value:match("^'(.*)'$")
            if quoted then
              value = quoted
            else
              value = value:gsub("%s+#.*$", "")
            end
            env[key] = value
          end
        end
        return env
      end

      -- nvim-dap kendi başına yalnızca <cwd>/.vscode/launch.json'u okur. nvim birden çok
      -- proje içeren bir klasörde (root) açıldığında, cwd'nin alt klasörlerindeki ve
      -- aktif buffer'ın projesindeki launch.json'ları da oku. Root'tayken hangi dosya
      -- açık olursa olsun tüm alt projelerin config'leri listelenir; aktif buffer'ın
      -- projesi en üstte. ${workspaceFolder} her config için kendi projesinin köküne açılır
      -- (nvim-dap'in kendi açılımı cwd'yi kullanırdı).
      local function read_project_configs(root)
        local path = root .. "/.vscode/launch.json"
        if vim.fn.filereadable(path) == 0 then
          return {}
        end
        local ok, configs = pcall(require("dap.ext.vscode").getconfigs, path)
        if not ok then
          vim.notify("Failed to read launch.json (" .. path .. "):\n" .. tostring(configs), vim.log.levels.WARN, { title = "DAP" })
          return {}
        end
        local project = vim.fn.fnamemodify(root, ":t")
        return vim.tbl_map(function(config)
          config = expand_workspace_vars(config, root)
          config.name = "[" .. project .. "] " .. config.name
          return config
        end, configs)
      end

      dap.providers.configs["project.launch.json"] = function(bufnr)
        local cwd = vim.fs.normalize(vim.uv.cwd())
        local roots, seen = {}, { [cwd] = true } -- cwd'deki dosyayı nvim-dap zaten okuyor
        local function add(dir)
          dir = dir and vim.fs.normalize(dir)
          if dir and not seen[dir] then
            seen[dir] = true
            table.insert(roots, dir)
          end
        end
        add(project_root(bufnr)) -- aktif buffer'ın projesi önce
        local subdirs = {}
        for name, type in vim.fs.dir(cwd) do
          if type == "directory" and not name:match("^%.") then
            table.insert(subdirs, cwd .. "/" .. name)
          end
        end
        table.sort(subdirs)
        for _, dir in ipairs(subdirs) do
          add(dir)
        end
        local all = {}
        for _, root in ipairs(roots) do
          vim.list_extend(all, read_project_configs(root))
        end
        return all
      end

      -- Debug başlamadan önce config'i hazırla. Tek listener: dap.listeners tablosu
      -- sırasız gezildiği için adımların sırası burada garanti edilir.
      dap.listeners.on_config["project_prepare"] = function(config)
        config = expand_workspace_vars(config, project_root())

        -- Delve varsayılan olarak outputMode="local" kullanır: debug edilen programın
        -- stdout/stderr'i dlv'nin kendi (detached) terminaline gider ve hiçbir yerde
        -- görünmez. "remote" ile delve çıktıyı DAP output event'i olarak gönderir,
        -- böylece loglar dap-ui'ın REPL panelinde akar.
        if config.type == "go" and config.request == "launch" and config.outputMode == nil then
          config.outputMode = "remote"
        end

        -- dap-ui'da console paneli yok: debugpy programı ayrı bir terminalde
        -- (integratedTerminal, varsayılan) başlatmasın; çıktı REPL'e gelsin.
        if (config.type == "python" or config.type == "debugpy")
          and (config.console == nil or config.console == "integratedTerminal" or config.console == "externalTerminal")
        then
          config.console = "internalConsole"
        end

        -- delve `go build`'i kendi süreç dizininde (nvim'in cwd'si) çalıştırır; config.cwd
        -- yalnızca debug edilen programın dizinidir. nvim root klasörde (go.mod yok)
        -- açıkken build "go.mod file not found" ile düşer. nvim-dap-go'nun adapter'ını
        -- sarıp delve'i config.cwd'de başlatıyoruz.
        if config.type == "go" and type(dap.adapters.go) == "function" and not vim.g.dap_go_cwd_wrapped then
          local original = dap.adapters.go
          dap.adapters.go = function(callback, client_config)
            original(function(adapter)
              adapter = vim.deepcopy(adapter)
              if adapter.executable and client_config.cwd then
                adapter.executable.cwd = client_config.cwd
              end
              callback(adapter)
            end, client_config)
          end
          vim.g.dap_go_cwd_wrapped = true
        end

        -- envFile VS Code eklentilerinin özelliğidir; delve/flutter adapter'ları tanımaz.
        -- Dosyayı okuyup env'e çeviriyoruz (config.env'deki değerler önceliklidir).
        if config.envFile then
          config.env = vim.tbl_extend("force", read_env_file(config.envFile), config.env or {})
          config.envFile = nil
        end

        -- Flutter: toolArgs'ta -d yoksa cihazı sor (birden fazla cihaz bağlıyken
        -- flutter debug_adapter kendisi soramaz).
        if config.type == "dart" and config.request == "launch" and not config.deviceId then
          local args = config.toolArgs or {}
          if not vim.tbl_contains(args, "-d") then
            local co = coroutine.running()
            vim.notify("Looking for Flutter devices…", vim.log.levels.INFO, { title = "DAP" })
            vim.system({ "flutter", "devices", "--machine" }, { text = true }, function(res)
              vim.schedule(function()
                local ok, devices = pcall(vim.json.decode, res.stdout or "")
                if not ok or type(devices) ~= "table" or #devices == 0 then
                  vim.notify("No Flutter devices found", vim.log.levels.WARN, { title = "DAP" })
                  return coroutine.resume(co, nil)
                end
                if #devices == 1 then
                  return coroutine.resume(co, devices[1])
                end
                vim.ui.select(devices, {
                  prompt = "Flutter device",
                  format_item = function(d)
                    return string.format("%s  (%s, %s)", d.name, d.targetPlatform, d.id)
                  end,
                }, function(choice)
                  coroutine.resume(co, choice)
                end)
              end)
            end)
            local device = coroutine.yield()
            if device then
              config.toolArgs = vim.list_extend({ "-d", device.id }, args)
            end
          end
        end
        if config.deviceId then
          config.toolArgs = vim.list_extend({ "-d", config.deviceId }, config.toolArgs or {})
          config.deviceId = nil
        end
        return config
      end

      -- Flutter/Dart: Flutter SDK'nın kendi DAP sunucusu.
      dap.adapters.dart = {
        type = "executable",
        command = vim.fn.exepath("flutter") ~= "" and vim.fn.exepath("flutter") or "flutter",
        args = { "debug_adapter" },
        options = { detached = false },
      }

      -- Dart dosyası kaydedilince açık Flutter debug oturumunda hot reload.
      vim.api.nvim_create_autocmd("BufWritePost", {
        group = vim.api.nvim_create_augroup("flutter_hot_reload", { clear = true }),
        pattern = "*.dart",
        callback = function()
          local session = dap.session()
          if session and session.config.type == "dart" then
            session:request("hotReload", { reason = "save" }, function() end)
          end
        end,
      })

      -- PHP Xdebug Adapter Configuration (Correct Mason VSCode extension path)
      local mason_path = vim.fn.stdpath("data") .. "/mason/packages/php-debug-adapter"
      local php_debug_js = mason_path .. "/extension/out/phpDebug.js"
      if vim.fn.filereadable(php_debug_js) == 0 then
        php_debug_js = mason_path .. "/out/phpDebug.js"
      end

      dap.adapters.php = {
        type = "executable",
        command = "node",
        args = { php_debug_js },
      }

      dap.configurations.php = {
        {
          type = "php",
          request = "launch",
          name = "Listen for Xdebug (Port 9003)",
          port = 9003,
          pathMappings = {
            ["${workspaceRoot}"] = "${workspaceRoot}",
          },
        },
        {
          type = "php",
          request = "launch",
          name = "Listen for Xdebug (Port 9000)",
          port = 9000,
          pathMappings = {
            ["${workspaceRoot}"] = "${workspaceRoot}",
          },
        },
      }

    end,
    keys = {
      {
        "<F5>",
        function() require("dap").continue() end,
        desc = "Debug: Start/Continue (project .vscode/launch.json)",
      },
      { "<F10>", function() require("dap").step_over() end, desc = "Debug: Step Over" },
      { "<F11>", function() require("dap").step_into() end, desc = "Debug: Step Into" },
      { "<F12>", function() require("dap").step_out() end, desc = "Debug: Step Out" },
      { "<leader>db", function() require("dap").toggle_breakpoint() end, desc = "Toggle Breakpoint" },
      { "<leader>dB", function() require("dap").set_breakpoint(vim.fn.input("Breakpoint condition: ")) end, desc = "Breakpoint Condition" },
      { "<leader>du", function() require("workspace.debug").toggle_ui() end, desc = "Toggle DAP UI" },
      {
        "<leader>dh",
        function()
          local s = require("dap").session()
          if s then s:request("hotReload", { reason = "manual" }, function() end) end
        end,
        desc = "Flutter Hot Reload",
      },
      {
        "<leader>dH",
        function()
          local s = require("dap").session()
          if s then s:request("hotRestart", { reason = "manual" }, function() end) end
        end,
        desc = "Flutter Hot Restart",
      },
    },
  },
}
