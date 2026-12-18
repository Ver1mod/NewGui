local test = {}
test.__index = test

local Player = game:GetService("Players").LocalPlayer

local CoreGui: PlayerGui = game:GetService("CoreGui")
local NewUI: ScreenGui

-- Returns the shared ScreenGui container, recreating it after a Destroy().
local function GetNewUI()
	if NewUI and NewUI.Parent then
		return NewUI
	end
	local Existing = CoreGui:FindFirstChild("NewUI")
	if Existing and Existing:IsA("ScreenGui") then
		NewUI = Existing
	else
		NewUI = Instance.new("ScreenGui", CoreGui)
		NewUI.Name = "NewUI"
	end
	return NewUI
end

-- Shared registry so a re-injected script can tear down previous instances.
local SHARED_KEY = "__NewUI_Library_Shared_v1"
local Shared = _G[SHARED_KEY]
if Shared == nil or Shared.Version ~= 1 then
	Shared = {
		Version = 1,
		Windows = {},
	}
	_G[SHARED_KEY] = Shared
end

local function ForgetWindow(Window)
	for i, W in ipairs(Shared.Windows) do
		if W == Window then
			table.remove(Shared.Windows, i)
			return
		end
	end
end

test.ElementOrder = {
	Button = 0,
	Toggle = 1,
	Label = 2,
	Box = 3
}
test.ElementSize = UDim2.new(1, 0, 0, 20)
test.Colors = {
	MainColor = Color3.fromRGB(14, 14, 14),
	ButtonColor = Color3.fromRGB(80,80,80),
	TextBoxColor = Color3.fromRGB(20,20,20),
	TextBoxBorder = Color3.fromRGB(36,36,36),
	LabelColor = Color3.fromRGB(24,24,24),
	ElementTransparency = 1,
	ElementHoverTransparency = 0
}
test.Lines = 0

local GuiObject = {}
GuiObject.__index = GuiObject
function GuiObject.new(Object: Instance, Source)
	local new = {}
	setmetatable(new, GuiObject)
	new.Instance = Object
	new.Source = Source
	return new
end

function GuiObject:ChangeOrder(Order: number)
	self.Source:GetElement("order", Order, self.Source).LayoutOrder = self.Instance.LayoutOrder
	self.Instance.LayoutOrder = Order
end

function GuiObject:Remove()
	local Body: Frame = self.Source.MainWindow.Body -- self.MainWindow.Body
	local Order = self.Instance.LayoutOrder
	self:CancelTimer()
	self.Instance:Destroy()
	self.Source.Lines -= 1
	for _, v: TextButton in Body:GetChildren() do
		if v:IsA("GuiObject") and v.LayoutOrder > Order then
			v.LayoutOrder -= 1
		end
	end
	self.Source:UpdateSize()
end

function GuiObject:CancelTimer()
	local TimerThread = self.TimerThread
	self.TimerThread = nil
	if TimerThread and coroutine.status(TimerThread) ~= "dead" then
		task.cancel(TimerThread)
	end
end

function GuiObject:Timer(Timer: number, Callback: () -> ()): thread
	self:CancelTimer()
	local TimerThread: thread
	TimerThread = task.delay(Timer, function()
		if self.TimerThread == TimerThread then
			self.TimerThread = nil
		end
		if self.Instance.Parent == nil then
			return
		end
		Callback()
	end)
	self.TimerThread = TimerThread
	if self.Source and self.Source._Threads then
		self.Source._Threads[#self.Source._Threads + 1] = TimerThread
	end
	return TimerThread
end

local ToggleObject = setmetatable({}, GuiObject)
ToggleObject.__index = ToggleObject
function ToggleObject.new(Object: Instance, Source)
	local new = setmetatable(GuiObject.new(Object, Source), ToggleObject)
	new.State = false
	return new
end

function ToggleObject:ChangeState(State: boolean)
	self.State = State
	local Status: Frame = self.Instance:FindFirstChildWhichIsA("Frame")
	if State then
		Status.BackgroundColor3 = Color3.fromRGB(70, 255, 28)
	else
		Status.BackgroundColor3 = Color3.fromRGB(255, 34, 45)
	end
end

function test.Create(ClassName: string, Properties): Instance
	local new = Instance.new(ClassName)
	for i, v in Properties do
		new[i] = v
	end
	return new
end

function test:_Connect(Signal, Callback)
	local Connection = Signal:Connect(Callback)
	self._Connections[#self._Connections + 1] = Connection
	return Connection
end

function test:_Spawn(Callback)
	local Threads = self._Threads
	local i = 1
	while i <= #Threads do
		if coroutine.status(Threads[i]) == "dead" then
			table.remove(Threads, i)
		else
			i += 1
		end
	end
	local Thread = task.spawn(Callback)
	table.insert(Threads, Thread)
	return Thread
end

function test:Close()
	if self._Destroyed then
		return
	end
	self._Destroyed = true

	for _, Thread in ipairs(self._Threads) do
		if coroutine.status(Thread) ~= "dead" then
			pcall(task.cancel, Thread)
		end
	end
	table.clear(self._Threads)

	for _, Connection in ipairs(self._Connections) do
		pcall(function()
			Connection:Disconnect()
		end)
	end
	table.clear(self._Connections)

	ForgetWindow(self)

	if self.MainWindow then
		self.MainWindow:Destroy()
	end
end

function test.Destroy()
	local Windows = {}
	for _, Window in ipairs(Shared.Windows) do
		Windows[#Windows + 1] = Window
	end
	for _, Window in ipairs(Windows) do
		if not Window._Destroyed then
			Window:Close()
		end
	end
	table.clear(Shared.Windows)

	if NewUI and NewUI.Parent then
		NewUI:Destroy()
	end
	NewUI = nil
end

function test.new(TitleText: string)
	local NewTest = setmetatable({}, test)
	NewTest.MainUI = false
	NewTest._Threads = {}
	NewTest._Connections = {}
	NewTest._Destroyed = false
	table.insert(Shared.Windows, NewTest)

	local UI = GetNewUI()

	-- MainWindow
	local Width: number = 0
	for _, v in UI:GetChildren() do
		if v:IsA("Frame") then
			Width += v.AbsoluteSize.X + 4
		end
	end
	
	NewTest.MainWindow = test.Create("Frame", {
		Parent = UI,
		Name = TitleText,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 200, 0, 20),
		Position = UDim2.new(0, Width, 0, 0)
	})
	
	local function DragModule(Gui: Frame)
		local Mouse: PlayerMouse = game:GetService("Players").LocalPlayer:GetMouse()
		local UIS = game:GetService("UserInputService")
		NewTest:_Connect(Gui.InputBegan, function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				NewTest:_Spawn(function()
					local Difference = Vector2.new(Mouse.X, Mouse.Y) - Gui.AbsolutePosition
					while UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
						local result = Vector2.new(Mouse.X, Mouse.Y) - Difference
						Gui.Position = UDim2.new(0, result.X, 0, result.Y)
						task.wait()
					end
				end)
			end
		end)
	end
	
	DragModule(NewTest.MainWindow)
	
	-- Body
	local Body: Frame = test.Create("Frame", {
		Parent = NewTest.MainWindow,
		Name = "Body",
		BackgroundColor3 = NewTest.Colors.MainColor,
		BorderSizePixel = 0,
		Size = UDim2.new(1,0,0,0),
		Position = UDim2.new(0,0,0,20),
		BackgroundTransparency = 0.2
	})
	
	-- Title
	local Title: TextLabel = test.Create("TextLabel", {
		Parent = NewTest.MainWindow,
		Name = "Title",
		BackgroundColor3 = NewTest.Colors.MainColor,
		Size = UDim2.new(0,200,0,20),
		BorderSizePixel = 0,
		BackgroundTransparency = 0.2,
		TextColor3 = Color3.fromRGB(255,255,255),
		Text = TitleText
	})
	
	-- TitleGrid
	test.Create("UIGridLayout", {
		Parent = Title,
		CellSize = UDim2.new(0,20,0,20),
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder
	})
	
	-- UIListLayout
	test.Create("UIListLayout", {
		Parent = Body,
		Padding = UDim.new(0, 1),
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	
	-- Hide button
	local HideButton = test.Create("TextButton", {
		Parent = Title,
		Name = "Hide",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 20, 0, 20),
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Text = "-"
	})
	
	NewTest:_Connect(HideButton.MouseButton1Up, function()
		Body.Visible = not Body.Visible
		if Body.Visible then
			HideButton.Text = "-"
		else
			HideButton.Text = "+"
		end
	end)
	
	-- UIGridLayout
	--local Grid = Instance.new("UIGridLayout", Body)
	--Grid.CellPadding = UDim2.new(0,0,0,2)
	--Grid.CellSize = UDim2.new(1,0,0,20)
	--Grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	return NewTest
end

-- AddToggle
function test:GetElement(Way2Get, Value, Source)
	local Body = Source.MainWindow.Body
	local Way2Get = string.lower(Way2Get)
	if Way2Get == "name" then
		for _, v:TextButton in Body:GetChildren() do
			if string.lower(v.Text) == string.lower(Value) then
				return v
			end
		end
	elseif Way2Get == "order" then
		for _, v:TextButton in Body:GetChildren() do
			if v:IsA("GuiObject") and v.LayoutOrder == Value then
				return v
			end
		end
	end
end
function test:UpdateSize()
	local Body: Frame = self.MainWindow.Body
	local Layout = Body:FindFirstChildOfClass("UIListLayout")
	local Padding = Layout and Layout.Padding.Offset or 0
	local Count = 0
	for _, Element in Body:GetChildren() do
		if Element:IsA("GuiObject") then
			Count += 1
		end
	end
	Body.Size = UDim2.new(1, 0, 0, Count * self.ElementSize.Y.Offset + math.max(Count - 1, 0) * Padding)
end
function test:RemoveElement(v: TextButton)
	local Body: Frame = self.MainWindow.Body -- self.MainWindow.Body
	local Order = v.LayoutOrder
	v:Destroy()
	self.Lines -= 1
	for _, v: TextButton in Body:GetChildren() do
		if v:IsA("GuiObject") and v.LayoutOrder > Order then
			v.LayoutOrder -= 1
		end
	end
	self:UpdateSize()
end
function test:AddToggle(Text: string, Callback)
	local Body = self.MainWindow.Body
	-- Toggle
	local Element: TextButton = Instance.new("TextButton", Body)
	Element.LayoutOrder = self.Lines
	Element.BackgroundColor3 = self.Colors.ButtonColor
	Element.BorderSizePixel = 0
	Element.TextColor3 = Color3.fromRGB(255,255,255)
	Element.Text = Text
	Element.Size = self.ElementSize
	Element.BackgroundTransparency = self.Colors.ElementTransparency
	-- Status
	local Status: Frame = Instance.new("Frame", Element)
	Status.Position = UDim2.new(0,180,0,0)
	Status.Size = UDim2.new(0,20,0,20)
	Status.BackgroundColor3 = Color3.fromRGB(255, 34, 45)
	Status.BorderSizePixel = 0
	-- Register toggle
	self.Lines += 1
	self:UpdateSize()

	-- Connect button
	self:_Connect(Element.MouseEnter, function()
		Element.BackgroundTransparency = self.Colors.ElementHoverTransparency
	end)
	self:_Connect(Element.MouseLeave, function()
		Element.BackgroundTransparency = self.Colors.ElementTransparency
	end)
	
	local ToggleObject = ToggleObject.new(Element, self)
	ToggleObject.State = false
	self:_Connect(Element.MouseButton1Up, function()
		ToggleObject:ChangeState(not ToggleObject.State)
		local State = ToggleObject.State
		self:_Spawn(function()
			Callback(State)
		end)
	end)
	return ToggleObject
end
function test:AddButton(Text:string, Callback)
	local Body = self.MainWindow.Body
	-- Toggle
	local Element: TextButton = Instance.new("TextButton", Body)
	Element.LayoutOrder = self.Lines
	Element.BackgroundColor3 = self.Colors.ButtonColor
	Element.BorderSizePixel = 0
	Element.TextColor3 = Color3.fromRGB(255,255,255)
	Element.Text = Text
	Element.Size = self.ElementSize
	Element.BackgroundTransparency = self.Colors.ElementTransparency
	Element.AutoButtonColor = false
	
	-- Register button
	self.Lines += 1
	self:UpdateSize()

	-- Connect button
	self:_Connect(Element.MouseEnter, function()
		Element.BackgroundTransparency = self.Colors.ElementHoverTransparency
	end)
	self:_Connect(Element.MouseLeave, function()
		Element.BackgroundTransparency = self.Colors.ElementTransparency
	end)
	self:_Connect(Element.MouseButton1Up, function()
		self:_Spawn(Callback)
	end)
	return GuiObject.new(Element, self)
end

function test:AddLabel(Text:string)
	local Body = self.MainWindow.Body
	-- Toggle
	local Element: TextLabel = Instance.new("TextLabel", Body)
	Element.LayoutOrder = self.Lines
	Element.BackgroundColor3 = self.Colors.LabelColor
	Element.BorderSizePixel = 0
	Element.TextColor3 = Color3.fromRGB(255,255,255)
	Element.Text = Text
	Element.Size = self.ElementSize
	Element.BackgroundTransparency = self.Colors.ElementTransparency
	-- Register button
	self.Lines += 1
	self:UpdateSize()

	return GuiObject.new(Element, self)
end

function test:AddBox(Text:string, Callback)
	local Body = self.MainWindow.Body
	-- Toggle
	local Element: TextBox = Instance.new("TextBox", Body)
	Element.LayoutOrder = self.Lines
	Element.BackgroundColor3 = self.Colors.TextBoxColor
	Element.BorderColor3 = self.Colors.TextBoxBorder
	Element.BorderMode = Enum.BorderMode.Inset
	Element.BorderSizePixel = 1
	Element.TextColor3 = Color3.fromRGB(255,255,255)
	Element.PlaceholderText = Text
	Element.Text = ""
	Element.Size = self.ElementSize
	Element.BackgroundTransparency = self.Colors.ElementTransparency
	-- Register button
	self.Lines += 1
	self:UpdateSize()

	self:_Connect(Element.FocusLost, function(enterPressed)
		if enterPressed then
			local Value = Element.Text
			self:_Spawn(function()
				Callback(Value)
			end)
			Element.PlaceholderText = string.format("%s | %s", Text, Value)
		end
		Element.Text = ""
	end)

	return GuiObject.new(Element, self)
end
return test
