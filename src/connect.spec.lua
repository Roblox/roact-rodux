return function()
	local connect = require(script.Parent.connect)

	local StoreProvider = require(script.Parent.StoreProvider)

	local Roact = require(script.Parent.Parent.Roact)
	local Rodux = require(script.Parent.Parent.Rodux)

	type AnyActionCreator = Rodux.ActionCreator<any, any>

	local function noop()
		return nil
	end

	local function NoopComponent()
		return nil
	end

	local function countReducer(state, action)
		state = state or 0

		if action.type == "increment" then
			return state + 1
		end

		return state
	end

	local reducer = Rodux.combineReducers({
		count = countReducer,
	})

	describe("Argument validation", function()
		it("should accept no arguments", function()
			connect()
		end)

		it("should accept one function", function()
			connect(noop)
		end)

		it("should accept two functions", function()
			connect(noop, noop)
		end)

		it("should accept only the second function", function()
			connect(nil, function() end)
		end)

		it("should accept one table of action creators", function()
			connect(nil, {
				foo = (function() end :: any) :: AnyActionCreator,
			})
		end)

		it("should accept action creators that are callable tables", function()
			connect(nil, {
				foo = Rodux.makeActionCreator("Foo", function() end),
			})
		end)

		it("should throw if not passed a component", function()
			local selector = function(store)
				return {}
			end

			expect(function()
				connect(selector)(nil)
			end).to.throw()
		end)
	end)

	it("should throw if not mounted under a StoreProvider", function()
		local ConnectedSomeComponent = connect()(NoopComponent)

		expect(function()
			Roact.mount(Roact.createElement(ConnectedSomeComponent))
		end).to.throw()
	end)

	it("should accept a higher-order function mapStateToProps", function()
		local function mapStateToProps()
			return function(state)
				return {
					count = state.count,
				}
			end
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(NoopComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		Roact.unmount(handle)
	end)

	it("should not accept a higher-order mapStateToProps that returns a non-table value", function()
		local function mapStateToProps()
			return function(state)
				return "nope"
			end
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(NoopComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		expect(function()
			Roact.mount(tree)
		end).to.throw()
	end)

	it("should not accept a mapStateToProps that returns a non-table value", function()
		local function mapStateToProps()
			return "nah"
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(NoopComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		expect(function()
			Roact.mount(tree)
		end).to.throw()
	end)

	it("should abort renders when mapStateToProps returns the same data", function()
		local function mapStateToProps(state)
			return {
				count = state.count,
			}
		end

		local renderCount = 0
		local function SomeComponent(props)
			renderCount = renderCount + 1
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(SomeComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		expect(renderCount).to.equal(1)

		store:dispatch({ type = "an unknown action" })
		store:flush()

		expect(renderCount).to.equal(1)

		store:dispatch({ type = "increment" })
		store:flush()

		expect(renderCount).to.equal(2)

		Roact.unmount(handle)
	end)

	it("should not call setState when mapStateToProps returns the same data", function()
		local function mapStateToProps(state)
			return {
				count = state.count,
			}
		end

		-- Count setState calls made by connections created while the spy is
		-- installed. Scheduling an update that ends up as a no-op still costs
		-- a render pass, so connect should not schedule one at all.
		local setStateCount = 0
		local originalSetState = Roact.Component.setState
		Roact.Component.setState = function(...)
			setStateCount = setStateCount + 1
			return originalSetState(...)
		end

		local renderCount = 0
		local lastCount = nil
		local function SomeComponent(props)
			renderCount = renderCount + 1
			lastCount = props.count
		end

		local ok, ConnectedSomeComponent = pcall(function()
			return connect(mapStateToProps)(SomeComponent)
		end)
		Roact.Component.setState = originalSetState
		assert(ok, ConnectedSomeComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		-- The mapped state did not change between init and didMount.
		expect(setStateCount).to.equal(0)
		expect(renderCount).to.equal(1)

		store:dispatch({ type = "an unknown action" })
		store:flush()

		expect(setStateCount).to.equal(0)
		expect(renderCount).to.equal(1)

		store:dispatch({ type = "increment" })
		store:flush()

		expect(setStateCount).to.equal(1)
		expect(renderCount).to.equal(2)
		expect(lastCount).to.equal(1)

		store:dispatch({ type = "an unknown action" })
		store:flush()

		expect(setStateCount).to.equal(1)
		expect(renderCount).to.equal(2)

		Roact.unmount(handle)
	end)

	it("should map store state with the latest props after the parent re-renders", function()
		local function mapStateToProps(state, props)
			return {
				value = state.count * props.multiplier,
			}
		end

		local lastValue = nil
		local function SomeComponent(props)
			lastValue = props.value
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(SomeComponent)

		local store = Rodux.Store.new(reducer)
		local function makeTree(multiplier)
			return Roact.createElement(StoreProvider, {
				store = store,
			}, {
				someComponent = Roact.createElement(ConnectedSomeComponent, {
					multiplier = multiplier,
				}),
			})
		end

		local handle = Roact.mount(makeTree(2))

		store:dispatch({ type = "increment" })
		store:flush()
		expect(lastValue).to.equal(2)

		handle = Roact.update(handle, makeTree(3))
		expect(lastValue).to.equal(3)

		store:dispatch({ type = "an unknown action" })
		store:flush()
		expect(lastValue).to.equal(3)

		store:dispatch({ type = "increment" })
		store:flush()
		expect(lastValue).to.equal(6)

		Roact.unmount(handle)
	end)

	it("should still report mapStateToProps errors thrown during a store change", function()
		local shouldThrow = false
		local function mapStateToProps(state)
			if shouldThrow then
				error("mapStateToProps failed")
			end

			return {
				count = state.count,
			}
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(NoopComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		shouldThrow = true
		store:dispatch({ type = "increment" })
		expect(function()
			store:flush()
		end).to.throw()

		shouldThrow = false
		Roact.unmount(handle)
	end)

	it("should only call mapDispatchToProps once and never re-render if no mapStateToProps was passed", function()
		local dispatchCount = 0
		local mapDispatchToProps = function(dispatch)
			dispatchCount = dispatchCount + 1

			return {
				increment = function()
					return dispatch({ type = "increment" })
				end,
			}
		end

		local renderCount = 0
		local function SomeComponent(props)
			renderCount = renderCount + 1
		end

		local ConnectedSomeComponent = connect(nil, mapDispatchToProps)(SomeComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		expect(dispatchCount).to.equal(1)
		expect(renderCount).to.equal(1)

		store:dispatch({ type = "an unknown action" })
		store:flush()

		expect(dispatchCount).to.equal(1)
		expect(renderCount).to.equal(1)

		store:dispatch({ type = "increment" })
		store:flush()

		expect(dispatchCount).to.equal(1)
		expect(renderCount).to.equal(1)

		Roact.unmount(handle)
	end)

	it("should dispatch the action using a table of action creators", function()
		local mapDispatchToProps = {
			increment = (function()
				return {
					type = "increment",
				}
			end :: any) :: AnyActionCreator,
		}

		local function SomeComponent(props)
			props.increment()
		end

		local ConnectedSomeComponent = connect(nil, mapDispatchToProps)(SomeComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		store.changed:connect(function(state)
			expect(state.count).to.equal(1)
		end)

		Roact.unmount(handle)
	end)

	it("should return result values from the dispatch passed to mapDispatchToProps", function()
		local function reducer()
			return 0
		end

		local function fiveThunk()
			return 5
		end

		local dispatch
		local function SomeComponent(props)
			dispatch = props.dispatch
		end

		local function mapDispatchToProps(dispatch)
			return {
				dispatch = dispatch,
			}
		end

		local ConnectedSomeComponent = connect(nil, mapDispatchToProps)(SomeComponent)

		-- We'll use the thunk middleware, as it should always return its result
		local store = Rodux.Store.new(reducer, nil, { Rodux.thunkMiddleware })
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			someComponent = Roact.createElement(ConnectedSomeComponent),
		})

		local handle = Roact.mount(tree)

		expect(dispatch).to.be.a("function")
		expect(dispatch(fiveThunk)).to.equal(5)

		Roact.unmount(handle)
	end)

	it("should allow fields to be assigned on connected components", function()
		local function mapStateToProps(state)
			return {
				count = state.count,
			}
		end

		local ConnectedSomeComponent = connect(mapStateToProps)(NoopComponent)

		expect(function()
			ConnectedSomeComponent.SomeEnum = {
				Value = 1,
			}
		end).never.to.throw()

		expect(ConnectedSomeComponent.SomeEnum).to.be.ok()
		expect(ConnectedSomeComponent.SomeEnum.Value).to.equal(1)
	end)

	-- Issue https://github.com/Roblox/roact-rodux/issues/48
	it("should never pass the store and innerProps to `mapStateToProps`", function()
		local somePropValue = {}
		local lastMappedProps = nil
		local function mapStateToProps(state, props)
			lastMappedProps = props
			expect(props.store).to.equal(nil)
			expect(props.innerProps).to.equal(nil)
			expect(props.somePropName).to.equal(somePropValue)
			return {
				count = state.count,
			}
		end
		local ConnectedComponent = connect(mapStateToProps)(NoopComponent)

		local store = Rodux.Store.new(reducer)
		local tree = Roact.createElement(StoreProvider, {
			store = store,
		}, {
			parent = Roact.createElement(ConnectedComponent, {
				somePropName = somePropValue,
			}),
		})

		local handle = Roact.mount(tree)

		store:dispatch({ type = "increment" })
		store:flush()

		expect(lastMappedProps.store).to.equal(nil)
		expect(lastMappedProps.innerProps).to.equal(nil)
		expect(lastMappedProps.somePropName).to.equal(somePropValue)

		Roact.unmount(handle)
	end)
end
