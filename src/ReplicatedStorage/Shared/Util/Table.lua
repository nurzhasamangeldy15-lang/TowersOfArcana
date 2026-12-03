--!strict

local TableUtil = {}

function TableUtil.shallowCopy(source: { [any]: any }): { [any]: any }
	local copy: { [any]: any } = {}
	for key, value in source do
		copy[key] = value
	end
	return copy
end

function TableUtil.keys(source: { [string]: any }): { string }
	local list = {}
	for key in source do
		table.insert(list, key)
	end
	table.sort(list)
	return list
end

return TableUtil
