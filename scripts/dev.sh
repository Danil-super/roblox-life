#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
export PATH="$PWD/.tools/bin:$HOME/.rokit/bin:$PATH"

require_tool() {
  command -v "$1" >/dev/null || { echo "Missing $1. Run python3 scripts/bootstrap.py or rokit install." >&2; exit 1; }
}

case "${1:-check}" in
  prepare)
    python3 scripts/prepare_analysis.py
    ;;
  format)
    require_tool stylua
    stylua src tests
    ;;
  lint)
    require_tool selene
    selene src tests
    ;;
  test)
    require_tool luau
    for suite in tests/*.test.luau; do
      luau "$suite"
    done
    python3 tests/Desktop.test.py
    python3 tests/SeatReturn.test.py
    python3 tests/VisitService.test.py
    python3 tests/HomePortal.test.py
    python3 tests/WorkwearService.test.py
    python3 tests/GiftService.test.py
    python3 tests/TeamService.test.py
    python3 tests/HomePlannerUI.test.py
    python3 tests/InventoryUI.test.py
    python3 tests/ShopFinishesUI.test.py
    python3 tests/HomeLights.test.py
    python3 tests/StoolService.test.py
    python3 tests/OwnWorkshopScene.test.py
    python3 tests/OwnWorkshopAccess.test.py
    python3 tests/OwnWorkshopClient.test.py
    python3 tests/OwnWorkshopDecorator.test.py
    python3 tests/CourierHandover.test.py
    python3 tests/CourierMountHintUI.test.py
    python3 tests/CourierInput.test.py
    python3 tests/RoadDrive.test.py
    python3 tests/CompactWash.test.py
    python3 tests/DoorService.test.py
    python3 tests/LampService.test.py
    python3 tests/NookService.test.py
    python3 tests/DistrictJobsUI.test.py
    python3 tests/DistrictRouteHandoff.test.py
    python3 tests/DistrictRewardUI.test.py
    python3 tests/CareerCourierChoiceUI.test.py
    python3 tests/HomeLightsUI.test.py
    python3 tests/WorldSignsUI.test.py
    python3 tests/ProfileLifecycle.test.py
    python3 tests/Diagnostics.test.py
    python3 tests/ProfileRetry.test.py
    python3 tests/ProfileRecoveryUI.test.py
    python3 tests/CharacterReadyUI.test.py
    python3 tests/RecoveryCamera.test.py
    python3 tests/StudioTest.test.py
    python3 tests/StudioUI.test.py
    python3 tests/StudioLocalQA.test.py
    python3 tests/StudioLaunch.test.py
    python3 tests/BuildRecovery.test.py
    python3 tests/BuildLifecycle.test.py
    python3 tests/RentalHomeService.test.py
    python3 tests/BuildGuidesUI.test.py
    python3 tests/PlacementUI.test.py
    python3 tests/BuildDrag.test.py
    python3 tests/BuildControls.test.py
    python3 tests/BuildControlText.test.py
    python3 tests/StoreUI.test.py
    python3 tests/PlacementAdapter.test.py
    python3 tests/PaintScopeAdapter.test.py
    python3 tests/PaintWorksite.test.py
    python3 tests/PaintShapeScene.test.py
    python3 tests/PaintWorksiteAdapter.test.py
    python3 tests/PaintWallFinish.test.py
    python3 tests/PaintPreparationScene.test.py
    python3 tests/PaintFurnitureCover.test.py
    python3 tests/PreparationPrompts.test.py
    python3 tests/PreparationTool.test.py
    python3 tests/PreparationGoal.test.py
    python3 tests/PreparationNavigationUI.test.py
    python3 tests/PaintRoller.test.py
    python3 tests/PaintPointer.test.py
    python3 tests/PaintCamera.test.py
    python3 tests/PaintFocus.test.py
    python3 tests/PaintLifecycle.test.py
    python3 tests/PaintFeedbackUI.test.py
    python3 tests/PaintSurfaceUI.test.py
    python3 tests/PaintEffectsUI.test.py
    python3 tests/WalkingRoute.test.py
    python3 tests/TravelUI.test.py
    python3 tests/MapArrivalUI.test.py
    python3 tests/HomeRouteUI.test.py
    python3 tests/WalletDisplay.test.py
    python3 tests/ModalControls.test.py
    python3 tests/JobResultUI.test.py
    python3 tests/PaintResultScene.test.py
    python3 tests/PaintOfferScene.test.py
    python3 tests/JobAbandonUI.test.py
    python3 tests/JobOffersUI.test.py
    python3 tests/JobWorkPlanUI.test.py
    python3 tests/JobAcceptanceAdapter.test.py
    python3 tests/ContractText.test.py
    python3 tests/ClientDialogueUI.test.py
    python3 tests/ClientTalk.test.py
    python3 tests/ClientDecorModels.test.py
    python3 tests/CreativeModels.test.py
    python3 tests/CreativePlannerUI.test.py
    python3 tests/HomeObjectiveUI.test.py
    python3 tests/FirstStepsUI.test.py
    python3 tests/PhoneInput.test.py
    python3 tests/FirstPurchase.test.py
    python3 tests/PurchaseUI.test.py
    python3 tests/HintsUI.test.py
    python3 tests/HudResizeUI.test.py
    python3 tests/StorageAdapter.test.py
    python3 tests/CloudBuild.test.py
    python3 tests/CloudEvidence.test.py
    ;;
  sourcemap)
    require_tool rojo
    rojo sourcemap default.project.json --include-non-scripts --output sourcemap.json
    ;;
  types)
    require_tool luau-lsp
    test -s .tools/definitions/roblox.d.luau || { echo "Run bash scripts/dev.sh prepare first" >&2; exit 1; }
    bash scripts/dev.sh sourcemap
    luau-lsp analyze --platform=roblox --definitions=.tools/definitions/roblox.d.luau --sourcemap=sourcemap.json src
    require_tool luau-analyze
    luau-analyze src/shared src/server/Domain tests
    ;;
  build)
    require_tool rojo
    mkdir -p build
    rojo build default.project.json --output build/roblox-life.rbxlx
    rojo build prototype.project.json --output build/sink-prototype.rbxlx
    python3 tests/Scene.test.py
    ;;
  studio)
    exec python3 scripts/studio_open.py
    ;;
  serve)
    require_tool rojo
    exec rojo serve default.project.json --address 127.0.0.1 --port 34872
    ;;
  check)
    require_tool stylua
    stylua --check src tests
    bash scripts/dev.sh lint
    bash scripts/dev.sh test
    bash scripts/dev.sh types
    bash scripts/dev.sh build
    ;;
  *) echo "Usage: bash scripts/dev.sh {prepare|format|lint|test|sourcemap|types|build|studio|serve|check}" >&2; exit 2 ;;
esac
