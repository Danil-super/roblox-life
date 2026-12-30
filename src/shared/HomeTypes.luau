--!strict
local HomePlan = require("./HomePlan")
local FurnitureLayout = require("./FurnitureLayout")
export type Pose = { x: number, z: number, rotationY: number }
export type Product = {
	id: string,
	bay: { x: number, z: number }?,
	dollars: number,
	modelVersion: number,
	width: number,
	depth: number,
	height: number,
}
export type Owned = HomePlan.Item
export type Finish = {
	id: string,
	surface: string,
	rgb: { number },
	locked: boolean,
	selected: boolean,
}
export type Career = {
	xp: number,
	level: number,
	toNext: number,
	reputation: number,
	paintingXP: number,
	assemblyXP: number,
	repairXP: number,
	transportXP: number,
	lastDistrict: {
		id: string,
		kind: string,
		dollars: number,
		xp: number,
		next: string,
	}?,
	paint: number,
	assembly: number,
	assemblyKinds: number?,
	door: number,
	lamps: number?,
	parcel: number,
	move: number,
	ownsCompact: boolean?,
	nook: boolean,
	atelier: boolean?,
}
export type Snapshot = {
	rental: {
		price: number,
		minutes: number,
		remaining: number,
		grace: number,
		returned: boolean,
		otherLayout: FurnitureLayout.Plan?,
	}?,
	career: Career?,
	finishes: { Finish }?,
	available: boolean,
	dollars: number,
	revision: number,
	editorId: string,
	homeName: string,
	origin: { number },
	nearHome: boolean,
	nearShop: boolean,
	items: { Owned },
	catalog: { Product },
	onboarding: string,
	error: string?,
	-- Correlates a purchase response, including refusal; ownership proves success.
	ack: string?,
	-- Placement response identity; a confirmed owned pose still proves success.
	placementAck: string?,
	storeAck: string?,
	openShop: boolean?,
	plan: HomePlan.Progress?,
	layout: FurnitureLayout.Plan?,
}
export type Preview = {
	editorId: string,
	itemId: string,
	sequence: number,
	revision: number,
	pose: Pose?,
	error: string?,
}
return {}
