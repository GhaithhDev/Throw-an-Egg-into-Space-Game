local InstanceUtils = {}

-- How long each hop of AwaitPath waits per attempt. Any timeout at all is what
-- keeps the engine from printing "Infinite yield possible", which is why this
-- loops on a bounded WaitForChild instead of calling the untimed form once.
local POLL_SECONDS = 1

-- After this long on one segment, say so once - with the path and the caller's
-- label, which is what the engine's own warning never tells you - and keep
-- waiting. A slow join is not a missing instance.
local SLOW_WARN_SECONDS = 10

local function PathToString(root: Instance, path: { string }, upTo: number): string
	local parts = { root.Name }
	for index = 1, upTo do
		table.insert(parts, path[index])
	end
	return table.concat(parts, ".")
end

-- Resolves a chain of child names under `root`, yielding until the whole chain
-- exists. Unlike WaitForChild it never gives up: a client that is merely slow to
-- replicate is indistinguishable from one that is missing the instance, and
-- giving up on the first has been the cause of features silently dying for a
-- whole session. Warns once per call if a segment is taking a long time, naming
-- `label` so the message is actionable, then keeps waiting.
--
-- Yields. Callers that must not yield (module scope, Init, event handlers) use
-- ObservePath instead.
function InstanceUtils.AwaitPath(root: Instance, path: { string }, label: string?): Instance
	local current: Instance = root

	for index, childName in path do
		local child = current:FindFirstChild(childName)
		if not child then
			local elapsed = 0
			local warned = false
			repeat
				child = current:WaitForChild(childName, POLL_SECONDS)
				if not child then
					elapsed += POLL_SECONDS
					if not warned and elapsed >= SLOW_WARN_SECONDS then
						warned = true
						warn(
							`[Await] {label or "?"}: still waiting for {PathToString(root, path, index)} after {elapsed}s`
								.. " - it will be used as soon as it replicates."
						)
					end
				end
			until child
		end
		current = child
	end

	return current
end

-- AwaitPath without the wait: the instance at the end of the chain of child
-- names under `root`, or nil if any of them is missing right now.
function InstanceUtils.FindPath(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, childName in path do
		current = current and current:FindFirstChild(childName)
	end
	return current
end

-- Non-blocking AwaitPath: resolves on its own thread and runs `callback` once the
-- whole path exists. Use this anywhere a yield would stall something else - above
-- all module scope and Init, which init.client.luau runs synchronously, so one
-- parked wait there freezes every controller queued behind it.
function InstanceUtils.ObservePath(
	root: Instance,
	path: { string },
	callback: (resolved: Instance) -> (),
	label: string?
)
	task.spawn(function()
		callback(InstanceUtils.AwaitPath(root, path, label))
	end)
end

-- Runs `callback` with `parent`'s child named `childName` as soon as it exists -
-- immediately if it's already there, otherwise once ChildAdded delivers it - then
-- stops listening. Use this instead of WaitForChild when the caller can't yield
-- (module Start functions, event handlers) and instead of a hand-rolled
-- FindFirstChild/ChildAdded pair. Returns the connection when it had to wait, so
-- the caller can cancel; returns nil when the child was already present.
function InstanceUtils.ObserveChild(
	parent: Instance,
	childName: string,
	callback: (child: Instance) -> ()
): RBXScriptConnection?
	local existing = parent:FindFirstChild(childName)
	if existing then
		callback(existing)
		return nil
	end

	local connection: RBXScriptConnection
	connection = parent.ChildAdded:Connect(function(child: Instance)
		if child.Name == childName then
			connection:Disconnect()
			callback(child)
		end
	end)
	return connection
end

-- Same as ObserveChild but keeps listening, so `callback` runs again every time a
-- child with that name is (re)parented in - for folders the server clears and
-- re-clones rather than reusing. Returns the connection so the caller can stop.
function InstanceUtils.ObserveChildPersistent(
	parent: Instance,
	childName: string,
	callback: (child: Instance) -> ()
): RBXScriptConnection
	local existing = parent:FindFirstChild(childName)
	if existing then
		callback(existing)
	end

	return parent.ChildAdded:Connect(function(child: Instance)
		if child.Name == childName then
			callback(child)
		end
	end)
end

-- Runs `callback` for every current child of `parent` and for every child added
-- afterwards. Returns the connection so the caller can stop listening.
function InstanceUtils.ObserveChildren(
	parent: Instance,
	callback: (child: Instance) -> ()
): RBXScriptConnection
	for _, child in parent:GetChildren() do
		callback(child)
	end
	return parent.ChildAdded:Connect(callback)
end

return InstanceUtils
