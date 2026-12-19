local _G, _M = getfenv(0), {}
setfenv(1, setmetatable(_M, {__index=_G}))

local API = _G.SortBagsAPI
if not API then
	return
end

local CATEGORY_LABEL = {
	hearth = '炉石 (hearth)',
	mount = '坐骑 (mount)',
	special = '特殊物品 (special)',
	key = '钥匙 (key)',
	tool = '工具 (tool)',
	gear = '装备 (gear)',
	ammo = '弹药 (ammo)',
	potion = '药水/合剂 (potion)',
	food = '食物/饮料 (food)',
	bandage = '绷带 (bandage)',
	consumable = '其他消耗品 (consumable)',
	conjured = '魔法制造 (conjured)',
	reagent = '施法材料 (reagent)',
	quest = '任务物品 (quest)',
	herb = '草药 (herb)',
	enchant = '附魔材料 (enchant)',
	trade = '专业材料 (trade)',
	recipe = '配方/图纸 (recipe)',
	other = '其他 (other)',
	junk = '灰色垃圾 (junk)',
}

local function CategoryLabel(name)
	return CATEGORY_LABEL[name] or name
end

-- Vanilla 1.12 does not have GetCursorInfo(); track picked-up bag items.
local lastPickedItemID
local origPickupContainerItem = _G.PickupContainerItem
if origPickupContainerItem then
	_G.PickupContainerItem = function(bag, slot)
		if not CursorHasItem() then
			local link = GetContainerItemLink(bag, slot)
			if link then
				local _, _, id = strfind(link, 'item:(%d+)')
				lastPickedItemID = tonumber(id)
			end
		end
		return origPickupContainerItem(bag, slot)
	end
end

local function GetCursorItemID()
	if not CursorHasItem() then
		return nil
	end
	if _G.GetCursorInfo then
		local kind, id = _G.GetCursorInfo()
		if kind == 'item' and id then
			return tonumber(id)
		end
	end
	return lastPickedItemID
end

local function Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage('|cff33ff99SortBags:|r ' .. msg)
end

local function ParseItemID(text)
	if not text then
		return nil
	end
	local _, _, id = strfind(text, 'item:(%d+)')
	if id then
		return tonumber(id)
	end
	local _, _, num = strfind(text, '(%d+)')
	if num then
		return tonumber(num)
	end
	return nil
end

local function FormatItemDisplay(itemID)
	local name, _, quality = GetItemInfo(itemID)
	if name then
		local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
		if color and color.hex then
			return color.hex .. name .. '|r'
		end
		return name
	end
	return 'Item #' .. tostring(itemID)
end

local frame
local selectedCategory = 'hearth'
local RefreshAll

local function CheckNotSorting()
	if API.IsSorting() then
		Print('正在整理背包，请等待整理完成后再修改配置。')
		return false
	end
	return true
end

local function AssignItemToCategory(itemID, catName)
	if not CheckNotSorting() then
		return
	end
	if not itemID or not catName then
		Print('请先提供有效的物品 ID 或拖放物品，并选择目标分类。')
		return
	end
	if API.SetItemOverride(itemID, catName) then
		Print(format('已将 %s 归入 %s。', FormatItemDisplay(itemID), CategoryLabel(catName)))
		if RefreshAll then
			RefreshAll()
		end
	end
end

local function BuildConfigFrame()
	if frame then
		return frame
	end

	local f = CreateFrame('Frame', 'SortBagsConfigFrame', UIParent)
	f:SetWidth(560)
	f:SetHeight(455)
	f:SetPoint('CENTER', UIParent, 'CENTER', 0, 20)
	f:SetFrameStrata('DIALOG')
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag('LeftButton')
	f:SetScript('OnDragStart', function() f:StartMoving() end)
	f:SetScript('OnDragStop', function() f:StopMovingOrSizing() end)
	f:SetBackdrop({
		bgFile = 'Interface\\DialogFrame\\UI-DialogBox-Background',
		edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
		tile = true,
		tileSize = 32,
		edgeSize = 32,
		insets = {left = 11, right = 12, top = 12, bottom = 11},
	})
	f:Hide()
	tinsert(UISpecialFrames, 'SortBagsConfigFrame')

	-- Header title
	local title = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormalLarge')
	title:SetPoint('TOP', f, 'TOP', 0, -16)
	title:SetText('SortBags 自定义排序配置')

	local closeBtn = CreateFrame('Button', nil, f, 'UIPanelCloseButton')
	closeBtn:SetPoint('TOPRIGHT', f, 'TOPRIGHT', -6, -6)

	-- Left column: Category priority list
	local catHeader = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
	catHeader:SetPoint('TOPLEFT', f, 'TOPLEFT', 22, -46)
	catHeader:SetText('分类排序顺序（越靠前越优先）')

	local catHint = f:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall')
	catHint:SetPoint('TOPLEFT', catHeader, 'BOTTOMLEFT', 0, -3)
	catHint:SetText('点击选中分类；也可直接将背包物品拖放到分类行上')

	local catBox = CreateFrame('Frame', nil, f)
	catBox:SetPoint('TOPLEFT', f, 'TOPLEFT', 18, -78)
	catBox:SetWidth(262)
	catBox:SetHeight(318)
	catBox:SetBackdrop({
		bgFile = 'Interface\\Tooltips\\UI-Tooltip-Background',
		edgeFile = 'Interface\\Tooltips\\UI-Tooltip-Border',
		tile = true,
		tileSize = 16,
		edgeSize = 14,
		insets = {left = 3, right = 3, top = 3, bottom = 3},
	})
	catBox:SetBackdropColor(0, 0, 0, 0.55)

	local CAT_VISIBLE = 13
	local CAT_ROW_HEIGHT = 23

	local catScroll = CreateFrame('ScrollFrame', 'SortBagsConfigCatScroll', catBox, 'FauxScrollFrameTemplate')
	catScroll:SetPoint('TOPLEFT', catBox, 'TOPLEFT', 4, -6)
	catScroll:SetPoint('BOTTOMRIGHT', catBox, 'BOTTOMRIGHT', -26, 6)

	local catRows = {}
	local RefreshCategoryList

	for i = 1, CAT_VISIBLE do
		local row = CreateFrame('Button', 'SortBagsConfigCatRow' .. i, catBox)
		row:SetHeight(CAT_ROW_HEIGHT)
		row:SetWidth(230)
		row:SetPoint('TOPLEFT', catBox, 'TOPLEFT', 6, -6 - (i - 1) * CAT_ROW_HEIGHT)

		local bg = row:CreateTexture(nil, 'BACKGROUND')
		bg:SetAllPoints(row)
		bg:SetTexture('Interface\\QuestFrame\\UI-QuestTitleHighlight')
		bg:SetBlendMode('ADD')
		bg:SetAlpha(0.28)
		bg:Hide()
		row.selectedBg = bg

		local hl = row:CreateTexture(nil, 'HIGHLIGHT')
		hl:SetAllPoints(row)
		hl:SetTexture('Interface\\QuestFrame\\UI-QuestTitleHighlight')
		hl:SetBlendMode('ADD')
		hl:SetAlpha(0.2)

		local label = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
		label:SetPoint('LEFT', row, 'LEFT', 4, 0)
		label:SetWidth(174)
		label:SetJustifyH('LEFT')
		row.label = label

		local downBtn = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate')
		downBtn:SetWidth(22)
		downBtn:SetHeight(19)
		downBtn:SetPoint('RIGHT', row, 'RIGHT', -2, 0)
		downBtn:SetText('v')
		row.downBtn = downBtn

		local upBtn = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate')
		upBtn:SetWidth(22)
		upBtn:SetHeight(19)
		upBtn:SetPoint('RIGHT', downBtn, 'LEFT', -2, 0)
		upBtn:SetText('^')
		row.upBtn = upBtn

		local function HandleRowDropOrSelect()
			if not row.catName then
				return
			end
			local cursorID = GetCursorItemID()
			if cursorID then
				ClearCursor()
				lastPickedItemID = nil
				selectedCategory = row.catName
				AssignItemToCategory(cursorID, row.catName)
				return
			end
			selectedCategory = row.catName
			RefreshAll()
		end

		row:SetScript('OnClick', HandleRowDropOrSelect)
		row:SetScript('OnReceiveDrag', HandleRowDropOrSelect)

		upBtn:SetScript('OnClick', function()
			if row.catIndex and CheckNotSorting() then
				if API.MoveCategory(row.catIndex, -1) then
					RefreshAll()
				end
			end
		end)

		downBtn:SetScript('OnClick', function()
			if row.catIndex and CheckNotSorting() then
				if API.MoveCategory(row.catIndex, 1) then
					RefreshAll()
				end
			end
		end)

		catRows[i] = row
	end

	RefreshCategoryList = function()
		local cfg = API.GetConfig()
		local order = cfg.categoryOrder
		local total = table.getn(order)
		FauxScrollFrame_Update(catScroll, total, CAT_VISIBLE, CAT_ROW_HEIGHT)
		local offset = FauxScrollFrame_GetOffset(catScroll)

		for i = 1, CAT_VISIBLE do
			local idx = offset + i
			local row = catRows[i]
			if idx <= total then
				local name = order[idx]
				row.catIndex = idx
				row.catName = name
				row.label:SetText(format('%d. %s', idx, CategoryLabel(name)))
				if name == selectedCategory then
					row.selectedBg:Show()
				else
					row.selectedBg:Hide()
				end
				if idx == 1 then
					row.upBtn:Disable()
				else
					row.upBtn:Enable()
				end
				if idx == total then
					row.downBtn:Disable()
				else
					row.downBtn:Enable()
				end
				row:Show()
			else
				row.catIndex = nil
				row.catName = nil
				row:Hide()
			end
		end
	end

	catScroll:SetScript('OnVerticalScroll', function()
		FauxScrollFrame_OnVerticalScroll(CAT_ROW_HEIGHT, RefreshCategoryList)
	end)

	-- Right column: Options + Item Overrides
	local rightX = 294

	local optHeader = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
	optHeader:SetPoint('TOPLEFT', f, 'TOPLEFT', rightX, -46)
	optHeader:SetText('排序选项')

	local function CreateCheckbox(name, labelText, yOffset, onToggle)
		local cb = CreateFrame('CheckButton', name, f, 'UICheckButtonTemplate')
		cb:SetWidth(24)
		cb:SetHeight(24)
		cb:SetPoint('TOPLEFT', f, 'TOPLEFT', rightX - 2, yOffset)
		local txt = getglobal(name .. 'Text')
		if txt then
			txt:SetText(labelText)
			txt:SetFontObject(GameFontHighlightSmall)
		end
		cb:SetScript('OnClick', function()
			if not CheckNotSorting() then
				RefreshAll()
				return
			end
			onToggle(cb:GetChecked() and true or false)
			RefreshAll()
		end)
		return cb
	end

	local rtlCheck = CreateCheckbox('SortBagsConfigRTLCheck', '从右到左排序 (Right to Left)', -68, function(checked)
		SetSortBagsRightToLeft(checked)
	end)

	local junkCheck = CreateCheckbox('SortBagsConfigJunkCheck', '灰色垃圾固定放最末尾', -92, function(checked)
		API.GetConfig().junkAtEnd = checked
	end)

	local qualityCheck = CreateCheckbox('SortBagsConfigQualityCheck', '同类物品按品质升序（低到高）', -116, function(checked)
		API.GetConfig().qualityAsc = checked
	end)

	-- Item override section
	local ovHeader = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
	ovHeader:SetPoint('TOPLEFT', f, 'TOPLEFT', rightX, -152)
	ovHeader:SetText('单品自定义归类')

	local selectedLabel = f:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
	selectedLabel:SetPoint('TOPLEFT', ovHeader, 'BOTTOMLEFT', 0, -5)
	selectedLabel:SetWidth(245)
	selectedLabel:SetJustifyH('LEFT')

	local dropBtn = CreateFrame('Button', 'SortBagsConfigDropBtn', f, 'UIPanelButtonTemplate')
	dropBtn:SetPoint('TOPLEFT', selectedLabel, 'BOTTOMLEFT', 0, -6)
	dropBtn:SetWidth(244)
	dropBtn:SetHeight(24)
	dropBtn:SetText('点击此处放入鼠标上的物品')

	local function HandleDropButton()
		local cursorID = GetCursorItemID()
		if cursorID then
			ClearCursor()
			lastPickedItemID = nil
			AssignItemToCategory(cursorID, selectedCategory)
		else
			Print('请先从背包拿起一件物品，再点击此按钮或左侧分类行。')
		end
	end
	dropBtn:SetScript('OnClick', HandleDropButton)
	dropBtn:SetScript('OnReceiveDrag', HandleDropButton)

	local idLabel = f:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall')
	idLabel:SetPoint('TOPLEFT', dropBtn, 'BOTTOMLEFT', 0, -8)
	idLabel:SetText('或输入物品 ID：')

	local idBox = CreateFrame('EditBox', 'SortBagsConfigItemIDBox', f, 'InputBoxTemplate')
	idBox:SetPoint('LEFT', idLabel, 'RIGHT', 8, 0)
	idBox:SetWidth(86)
	idBox:SetHeight(20)
	idBox:SetAutoFocus(false)
	idBox:SetScript('OnEscapePressed', function() idBox:ClearFocus() end)

	local addBtn = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
	addBtn:SetPoint('LEFT', idBox, 'RIGHT', 6, 0)
	addBtn:SetWidth(58)
	addBtn:SetHeight(22)
	addBtn:SetText('添加')

	local function SubmitItemID()
		local itemID = ParseItemID(idBox:GetText())
		if not itemID then
			Print('请输入有效的数字物品 ID。')
			return
		end
		idBox:SetText('')
		idBox:ClearFocus()
		AssignItemToCategory(itemID, selectedCategory)
	end

	addBtn:SetScript('OnClick', SubmitItemID)
	idBox:SetScript('OnEnterPressed', SubmitItemID)

	-- Overrides list box
	local ovBox = CreateFrame('Frame', nil, f)
	ovBox:SetPoint('TOPLEFT', idLabel, 'BOTTOMLEFT', -2, -10)
	ovBox:SetWidth(248)
	ovBox:SetHeight(156)
	ovBox:SetBackdrop({
		bgFile = 'Interface\\Tooltips\\UI-Tooltip-Background',
		edgeFile = 'Interface\\Tooltips\\UI-Tooltip-Border',
		tile = true,
		tileSize = 16,
		edgeSize = 14,
		insets = {left = 3, right = 3, top = 3, bottom = 3},
	})
	ovBox:SetBackdropColor(0, 0, 0, 0.55)

	local OV_VISIBLE = 6
	local OV_ROW_HEIGHT = 24

	local ovScroll = CreateFrame('ScrollFrame', 'SortBagsConfigOvScroll', ovBox, 'FauxScrollFrameTemplate')
	ovScroll:SetPoint('TOPLEFT', ovBox, 'TOPLEFT', 4, -6)
	ovScroll:SetPoint('BOTTOMRIGHT', ovBox, 'BOTTOMRIGHT', -26, 6)

	local ovEmptyText = ovBox:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall')
	ovEmptyText:SetPoint('CENTER', ovBox, 'CENTER', -8, 0)
	ovEmptyText:SetText('暂无单品覆盖规则')

	local ovRows = {}
	local RefreshOverrideList

	for i = 1, OV_VISIBLE do
		local row = CreateFrame('Frame', 'SortBagsConfigOvRow' .. i, ovBox)
		row:SetHeight(OV_ROW_HEIGHT)
		row:SetWidth(216)
		row:SetPoint('TOPLEFT', ovBox, 'TOPLEFT', 6, -6 - (i - 1) * OV_ROW_HEIGHT)
		row:EnableMouse(true)

		local text = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
		text:SetPoint('LEFT', row, 'LEFT', 2, 0)
		text:SetWidth(186)
		text:SetJustifyH('LEFT')
		row.text = text

		local delBtn = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate')
		delBtn:SetWidth(22)
		delBtn:SetHeight(18)
		delBtn:SetPoint('RIGHT', row, 'RIGHT', -2, 0)
		delBtn:SetText('x')
		row.delBtn = delBtn

		delBtn:SetScript('OnClick', function()
			if row.itemID and CheckNotSorting() then
				API.RemoveItemOverride(row.itemID)
				RefreshAll()
			end
		end)

		row:SetScript('OnEnter', function()
			if row.itemID then
				GameTooltip:SetOwner(row, 'ANCHOR_RIGHT')
				if GetItemInfo(row.itemID) then
					GameTooltip:SetHyperlink('item:' .. row.itemID .. ':0:0:0')
				else
					GameTooltip:SetText('Item #' .. tostring(row.itemID))
				end
				GameTooltip:Show()
			end
		end)
		row:SetScript('OnLeave', function()
			GameTooltip:Hide()
		end)

		ovRows[i] = row
	end

	RefreshOverrideList = function()
		local cfg = API.GetConfig()
		local entries = {}
		for itemID, catName in cfg.itemOverrides do
			tinsert(entries, {itemID = itemID, catName = catName})
		end
		sort(entries, function(a, b)
			return a.itemID < b.itemID
		end)

		local total = table.getn(entries)
		if total == 0 then
			ovEmptyText:Show()
		else
			ovEmptyText:Hide()
		end

		FauxScrollFrame_Update(ovScroll, total, OV_VISIBLE, OV_ROW_HEIGHT)
		local offset = FauxScrollFrame_GetOffset(ovScroll)

		for i = 1, OV_VISIBLE do
			local idx = offset + i
			local row = ovRows[i]
			if idx <= total then
				local entry = entries[idx]
				row.itemID = entry.itemID
				row.text:SetText(format('%s -> |cffffff00%s|r', FormatItemDisplay(entry.itemID), entry.catName))
				row:Show()
			else
				row.itemID = nil
				row:Hide()
			end
		end
	end

	ovScroll:SetScript('OnVerticalScroll', function()
		FauxScrollFrame_OnVerticalScroll(OV_ROW_HEIGHT, RefreshOverrideList)
	end)

	-- Bottom action buttons
	local sortBagsBtn = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
	sortBagsBtn:SetWidth(110)
	sortBagsBtn:SetHeight(24)
	sortBagsBtn:SetPoint('BOTTOMLEFT', f, 'BOTTOMLEFT', 18, 18)
	sortBagsBtn:SetText('立即整理背包')
	sortBagsBtn:SetScript('OnClick', function()
		SortBags()
	end)

	local sortBankBtn = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
	sortBankBtn:SetWidth(95)
	sortBankBtn:SetHeight(24)
	sortBankBtn:SetPoint('LEFT', sortBagsBtn, 'RIGHT', 8, 0)
	sortBankBtn:SetText('整理银行')
	sortBankBtn:SetScript('OnClick', function()
		SortBankBags()
	end)

	local resetBtn = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
	resetBtn:SetWidth(95)
	resetBtn:SetHeight(24)
	resetBtn:SetPoint('LEFT', sortBankBtn, 'RIGHT', 8, 0)
	resetBtn:SetText('恢复默认')
	resetBtn:SetScript('OnClick', function()
		if CheckNotSorting() then
			API.ResetConfig()
			selectedCategory = 'hearth'
			Print('已恢复默认排序配置。')
			RefreshAll()
		end
	end)

	local doneBtn = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
	doneBtn:SetWidth(80)
	doneBtn:SetHeight(24)
	doneBtn:SetPoint('BOTTOMRIGHT', f, 'BOTTOMRIGHT', -18, 18)
	doneBtn:SetText('关闭')
	doneBtn:SetScript('OnClick', function()
		f:Hide()
	end)

	RefreshAll = function()
		local cfg = API.GetConfig()
		rtlCheck:SetChecked(GetSortBagsRightToLeft() and 1 or nil)
		junkCheck:SetChecked(cfg.junkAtEnd and 1 or nil)
		qualityCheck:SetChecked(cfg.qualityAsc and 1 or nil)
		selectedLabel:SetText('当前目标分类：|cffffd200' .. CategoryLabel(selectedCategory) .. '|r')
		RefreshCategoryList()
		RefreshOverrideList()
	end

	f:SetScript('OnShow', RefreshAll)

	frame = f
	return f
end

function _G.SortBagsShowConfig()
	local f = BuildConfigFrame()
	if f:IsShown() then
		f:Hide()
	else
		f:Show()
	end
end

_G.SLASH_SORTBAGS1 = '/sortbags'
_G.SLASH_SORTBAGS2 = '/sb'
_G.SlashCmdList['SORTBAGS'] = function(msg)
	local cmd = strlower(gsub(msg or '', '^%s*(.-)%s*$', '%1'))
	if cmd == '' or cmd == 'config' or cmd == 'ui' then
		_G.SortBagsShowConfig()
	elseif cmd == 'sort' then
		SortBags()
	elseif cmd == 'bank' then
		SortBankBags()
	elseif cmd == 'dump' then
		SortBagsDump()
	elseif cmd == 'reset' then
		if CheckNotSorting() then
			API.ResetConfig()
			Print('已恢复默认排序配置。')
			if frame and frame:IsShown() then
				RefreshAll()
			end
		end
	else
		Print('可用命令：/sb（打开配置界面）、/sb sort（整理背包）、/sb bank（整理银行）、/sb dump（查看物品分类）、/sb reset（恢复默认）')
	end
end
