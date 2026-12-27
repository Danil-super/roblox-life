--!strict
local Profile = require("../src/server/Domain/Profile")
local Jobs = require("../src/server/Domain/Jobs")
local Economy = require("../src/server/Domain/Economy")
local Config = require("../src/server/Domain/EconomyConfig")

local function checkpoint(): Profile.PaintFinish
	return { columns = 12, rows = 8, masks = { string.rep("1", 84) .. string.rep("0", 12) } }
end

local github = Profile.new(311)
assert(Jobs.accept(github, "github-wall"), "Could not create a tutorial fixture")
github.schemaVersion = 4
github.revision = 8
local saved = assert(github.jobs.active, "Tutorial job missing")
saved.checkpoint = checkpoint()
local migrated = assert(Profile.decode(github, 311), "Legacy GitHub v4 checkpoint was lost")
assert(
	migrated.schemaVersion == Profile.CHECKPOINT_SCHEMA_VERSION and migrated.revision == 8,
	"Unexpected migrated schema or revision"
)
assert(
	assert(
		assert(migrated.jobs.active, "Migrated job is missing").checkpoint,
		"Migrated checkpoint is missing"
	).masks[1]
			== checkpoint().masks[1]
		and migrated.wallet.dollars == 0
		and migrated.jobs.completedCount == 0,
	"Migration changed a checked mask or paid an unfinished contract"
)
local repeated = assert(Profile.decode(migrated, 311), "Migrated v27 no longer reads")
assert(
	assert(
		assert(repeated.jobs.active, "Repeated job missing").checkpoint,
		"Repeated checkpoint missing"
	).masks[1] == checkpoint().masks[1],
	"Repeated decode changed the mask"
)
saved.checkpoint = { columns = 12, rows = 8, masks = { string.rep("x", 96) } }
assert(not Profile.decode(github, 311), "Malformed legacy checkpoint was accepted")
saved.checkpoint = nil
assert(Profile.decode(github, 311), "Legacy GitHub v4 without a checkpoint did not survive")

local desktop = Profile.new(312)
desktop.schemaVersion = 4
desktop.stoolsBuilt = 2
desktop.revision = 3
local retained =
	assert(Profile.decode(desktop, 312), "Legacy desktop stool profile did not survive")
assert(
	retained.schemaVersion == 4 and retained.stoolsBuilt == 2 and retained.revision == 3,
	"Legacy stool profile was rewritten"
)
assert(Jobs.accept(desktop, "desktop-wall"))
assert(desktop.jobs.active).checkpoint = checkpoint()
assert(not Profile.decode(desktop, 312), "An ambiguous v4 combined layout was accepted")

local combined = Profile.new(313)
combined.onboarding = { step = "DONE", completed = true }
combined.progression.xp = Config.proRoller.xp
combined.progression.paintingXP = Config.proRoller.xp
combined.wallet.dollars = 900
combined.stoolsBuilt = 2
assert(Jobs.accept(combined, "combined-work", "paint-duo-v1"))
assert(Economy.acquireRoller(combined, "combined-work", false), "Could not rent the pro roller")
combined.schemaVersion = Profile.CHECKPOINT_SCHEMA_VERSION
local rental = assert(combined.jobs.active, "Rented job is missing")
rental.checkpoint = checkpoint()
local current =
	assert(Profile.decode(combined, 313), "Combined checkpoint and rental did not survive")
local restored = assert(current.jobs.active, "Reloaded job is missing")
assert(
	restored.proRental and current.stoolsBuilt == 2 and current.wallet.dollars == 855,
	"Reload changed rental, stool count or balance"
)
assert(
	assert(restored.checkpoint, "Reloaded checkpoint missing").masks[1] == checkpoint().masks[1],
	"Reload changed combined mask"
)
local floor = combined.housing.floorFinish
combined.housing.floorFinish = nil
assert(not Profile.decode(combined, 313), "A combined profile accepted a partial interior")
combined.housing.floorFinish = floor
rental.status = "Abandoned"
assert(not Profile.decode(combined, 313), "An abandoned job retained a checkpoint and a rental")
print("PASS branch migration: both legacy v4 layouts, v27 combined save, and malformed records")
