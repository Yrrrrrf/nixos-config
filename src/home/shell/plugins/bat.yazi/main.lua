local M = {}

function M:peek(job)
	if not job.file then
		return
	end

	local path = tostring(job.file.url)
	local child, err
	if path:sub(-3) == ".nu" then
		-- Real Nushell parser highlighting via built-in nu-highlight.
		child, err = Command("nu")
			:env("YAZI_FILE", path)
			:arg({ "-c", "open --raw $env.YAZI_FILE | nu-highlight" })
			:stdout(Command.PIPED)
			:stderr(Command.PIPED)
			:spawn()
	else
		-- Theme and map-syntax come from ~/.config/bat/config (managed by shell.nix).
		child, err = Command("bat")
			:arg({ "--style", "plain", "--color", "always", path })
			:stdout(Command.PIPED)
			:stderr(Command.PIPED)
			:spawn()
	end

	if not child then
		return ya.preview_widget(job, ui.Text.parse("bat error: " .. tostring(err)):area(job.area):wrap(ui.Wrap.YES))
	end

	local limit = job.area.h
	local i, outs = 0, {}
	repeat
		local next, event = child:read_line()
		if event ~= 0 then
			break
		end
		i = i + 1
		if i > job.skip then
			outs[#outs + 1] = next
		end
	until i >= job.skip + limit

	child:start_kill()

	if job.skip > 0 and #outs == 0 then
		ya.emit("peek", { math.max(0, job.skip - limit), only_if = job.file.url, upper_bound = false })
		return
	end

	local s = table.concat(outs, ""):gsub("\t", "  ")
	ya.preview_widget(job, ui.Text.parse(s):area(job.area):wrap(ui.Wrap.YES))
end

function M:seek(job)
	local h = cx.active.current.hovered
	if h and h.url == job.file.url then
		ya.emit("peek", { math.max(0, cx.active.preview.skip + job.units), only_if = job.file.url })
	end
end

return M
