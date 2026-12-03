--!strict

local Signal = {}

export type Connection = {
	Disconnect: (self: Connection) -> (),
}

export type Signal = {
	Connect: (self: Signal, callback: (...any) -> ()) -> Connection,
	Fire: (self: Signal, ...any) -> (),
	Destroy: (self: Signal) -> (),
}

function Signal.new(): Signal
	local listeners: { (...any) -> () } = {}
	local alive = true

	local signal = {}

	function signal:Connect(callback: (...any) -> ()): Connection
		table.insert(listeners, callback)
		local connection = {} :: Connection
		function connection:Disconnect()
			local index = table.find(listeners, callback)
			if index then
				table.remove(listeners, index)
			end
		end
		return connection
	end

	function signal:Fire(...: any)
		if not alive then
			return
		end
		local snapshot = table.clone(listeners)
		for _, callback in snapshot do
			callback(...)
		end
	end

	function signal:Destroy()
		alive = false
		table.clear(listeners)
	end

	return signal :: Signal
end

return Signal
