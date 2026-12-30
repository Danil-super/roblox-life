--!strict
local Finishes = require("./FurnitureFinishes")
local en: { [string]: string } = {
	title = "NEIGHBORHOOD FIXER",
	home = "HOME",
	room = "Your first home",
	close = "Close",
	roomInfo = "A free room of your own. Step outside and explore the neighborhood.",
	returnHome = "Return home",
	loading = "Connecting your profile…",
	ready = "Profile connected",
	error = "Your profile could not be confirmed. Progress is protected. Please rejoin in a moment.",
	preview = "Local preview · progress lasts until the server stops",
	persistent = "Cloud profile storage",
	objective = "Make yourself at home",
	hint = "Explore your room and the street. Open HOME to return here.",
	private = "Private · only you can enter",
	balance = "Dollars",
	xp = "Painting experience",
}
local ru: { [string]: string } = {
	title = "МАСТЕР НА РАЙОНЕ",
	home = "ДОМ",
	room = "Твой первый дом",
	close = "Закрыть",
	roomInfo = "Бесплатная личная комната. Выйди на улицу и осмотрись в районе.",
	returnHome = "Вернуться домой",
	loading = "Подключаем твой профиль…",
	ready = "Профиль подключён",
	error = "Не удалось подтвердить профиль. Прогресс защищён. Перезайди немного позже.",
	preview = "Локальный тест · прогресс до закрытия сервера",
	persistent = "Облачное хранение профиля",
	objective = "Осмотрись в новом доме",
	hint = "Исследуй комнату и улицу. Кнопка ДОМ поможет вернуться.",
	private = "Личная комната · вход только для тебя",
	balance = "Доллары",
	xp = "Опыт покраски",
}
en["paintEffectsFull"], ru["paintEffectsFull"] =
	"Painting: smooth effects", "Покраска: плавные эффекты"
en["paintEffectsLight"], ru["paintEffectsLight"] =
	"Painting: light effects", "Покраска: лёгкие эффекты"
en["paintEffectsHint"] = "Fewer effects this session.\nCoverage and rewards stay the same."
ru["paintEffectsHint"] =
	"Меньше эффектов на этот сеанс.\nПокрытие и награда прежние."
en["jobs"] = "Jobs"
en["workPlanTitle"], ru["workPlanTitle"] = "Work plan", "План работ"
en["workPlanStep"], ru["workPlanStep"] = "Step %d/%d", "Шаг %d/%d"
en["workPlanDone"], ru["workPlanDone"] = "Done", "Готово"
en["workPlanCurrent"], ru["workPlanCurrent"] = "Now", "Сейчас"
en["workPlanNext"], ru["workPlanNext"] = "Next", "Далее"
en["workPlanPaint"], ru["workPlanPaint"] =
	"Paint and check the wall", "Покрась и проверь стену"
en["workPlanWallChecked"], ru["workPlanWallChecked"] =
	"Wall checked", "Стена проверена"
en["workPlanPaintHint"] =
	"Paint the wall, then use Inspect result. Coverage alone does not accept the work."
ru["workPlanPaintHint"] =
	"Покрась стену, затем нажми «Проверить результат». Одного покрытия недостаточно для приёмки."
en["workPlanReviewHint"] =
	"Coverage reached. Inspect result; painting time is also checked. Then hand over to the client."
ru["workPlanReviewHint"] =
	"Покрытие набрано. Нажми «Проверить результат»: учитывается и время покраски. Затем сдай работу клиенту."
en["workPlanNextHint"] =
	"This wall passed inspection. Continue to the next wall. Payment follows handover of the whole order."
ru["workPlanNextHint"] =
	"Эта стена проверена. Перейди к следующей. Оплата — после сдачи всего заказа."
en["acceptRetry"], ru["acceptRetry"] = "Retry acceptance", "Повторить принятие"
en["acceptPendingStatus"], ru["acceptPendingStatus"] =
	"Checking this order request…", "Проверяем принятие заказа…"
en["acceptPendingHint"] =
	"Waiting for confirmation. Retry checks the same offer. Closing the phone keeps this request."
ru["acceptPendingHint"] =
	"Ждём подтверждения. Повтор относится к тому же предложению. Закрытие телефона сохраняет запрос."
ru["jobs"] = "Заказы"
en["map"] = "Map"
ru["map"] = "Карта"
en["backHome"] = "← Home"
ru["backHome"] = "← Дом"
en["jobOffer"] = "Paint a client’s room"
ru["jobOffer"] = "Покрась комнату клиента"
en["jobInspect"] = "Inspect the wall"
ru["jobInspect"] = "Осмотри стену"
en["jobPrepare"] = "Protect the floor"
ru["jobPrepare"] = "Защити пол плёнкой"
en["jobColor"] = "Choose a roller and the requested paint"
ru["jobColor"] = "Выбери валик и нужную краску"
en["jobPaint"] = "Paint the wall with your roller"
ru["jobPaint"] = "Покрась стену валиком"
en["jobReady"] = "The wall is ready for handover"
ru["jobReady"] = "Стена готова к приёмке"
en["jobDone"] = "Order completed!"
ru["jobDone"] = "Заказ выполнен!"
en["acceptJob"] = "Accept order"
ru["acceptJob"] = "Взять заказ"
en["anotherJob"] = "Take another order"
ru["anotherJob"] = "Взять следующий заказ"
en["inspectWall"] = "Inspect wall"
ru["inspectWall"] = "Осмотреть стену"
en["protectFloor"] = "Lay protective film"
ru["protectFloor"] = "Постелить плёнку"
en["useRoller"] = "Use roller"
ru["useRoller"] = "Взять валик"
en["touchUpGaps"] = "This wall passes inspection. Unpainted areas: %d. Want to touch them up?"
ru["touchUpGaps"] =
	"Стена прошла проверку. Осталось непрокрашенных участков: %d. Хочешь их докрасить?"
en["touchUpRewardChoice"] = "Hand it in for $%d now, or paint every gap for $%d."
ru["touchUpRewardChoice"] =
	"Можно сдать за $%d сейчас или докрасить все пропуски и получить $%d."
en["touchUpPaint"] = "Touch up"
ru["touchUpPaint"] = "Докрасить"
en["submitJob"] = "Hand over the work"
ru["submitJob"] = "Сдать работу"
en["cancelJob"] = "Abandon order · no penalty"
ru["cancelJob"] = "Отказаться · без штрафа"
en["offerHint"] = "Open HOME → Jobs to start your first paid job."
ru["offerHint"] =
	"Открой ДОМ → Заказы, чтобы начать первую работу."
en["jobRouteHint"] = "Follow the arrow to your client. Use Jobs for the next step."
ru["jobRouteHint"] =
	"Иди по стрелке к клиенту. Следующий шаг — в Заказах."
en["doneHint"] = "Reward credited. You can take another order."
ru["doneHint"] =
	"Награда зачислена. Можно взять следующий заказ."
en["paintDrag"] = "Drag the roller over the wall"
en["streetHomes"], ru["streetHomes"] = "Homes", "Квартиры"
en["streetClients"], ru["streetClients"] = "Clients", "Заказчики"
en["streetShop"], ru["streetShop"] = "Furniture", "Мебель"
en["streetMyHome"], ru["streetMyHome"] = "My home", "Мой дом"
en["streetPrivateHome"], ru["streetPrivateHome"] = "Private home", "Частная комната"
en["visitsTitle"], ru["visitsTitle"] = "Guests", "Гости"
en["teamTitle"], ru["teamTitle"] = "Team", "Команда"
en["teamUnlock"], ru["teamUnlock"] =
	"Finish your first room to take a team contract.",
	"Обустрой первую комнату, чтобы открыть командные заказы."
en["teamContract"], ru["teamContract"] =
	"The reading workshop", "Читальная мастерская"
en["teamCreate"], ru["teamCreate"] = "Create a team", "Создать команду"
en["teamOffer"], ru["teamOffer"] =
	"Reading workshop · Stool and lamp · Split $%d by contribution",
	"Читальная мастерская · Табурет и светильник · $%d делятся по вкладу"
en["teamStart"], ru["teamStart"] =
	"Start workshop contract", "Начать заказ мастерской"
en["teamLeave"], ru["teamLeave"] = "Leave the team", "Выйти из команды"
en["teamEnter"], ru["teamEnter"] = "Go to the workshop", "В мастерскую"
en["teamInvited"], ru["teamInvited"] =
	"Open Team to see your invitation.",
	"В телефоне ждёт приглашение в команду."
en["teamInvitationSent"], ru["teamInvitationSent"] =
	"Invitation sent.", "Приглашение отправлено."
en["teamInvitation"], ru["teamInvitation"] =
	"%s invites you to a team.", "%s приглашает тебя в команду."
en["teamAccept"], ru["teamAccept"] = "Join team", "Вступить в команду"
en["teamAssembly"], ru["teamAssembly"] =
	"Stool · left bench", "Табурет · левый верстак"
en["teamLamp"], ru["teamLamp"] =
	"Lamp · right bench", "Светильник · правый верстак"
en["teamClaim"], ru["teamClaim"] = "Take task · %s", "Взять задачу · %s"
en["teamRelease"], ru["teamRelease"] = "Release task", "Освободить задачу"
en["teamProgress"], ru["teamProgress"] = "%s\n%d/%d · %s", "%s\n%d/%d · %s"
en["teamDone"], ru["teamDone"] = "Ready", "Готово"
en["teamFree"], ru["teamFree"] = "Available", "Свободно"
en["teamOffline"], ru["teamOffline"] = "Offline teammate", "Участник офлайн"
en["teamLeader"], ru["teamLeader"] = "Leader", "Лидер"
en["teamContribution"], ru["teamContribution"] = "%s · Contribution %d", "%s · Вклад %d"
en["teamFinish"], ru["teamFinish"] = "Hand over the project", "Сдать проект"
en["teamLeaderSubmit"], ru["teamLeaderSubmit"] =
	"Both tasks are ready. Hand over at the centre desk.",
	"Обе задачи готовы. Сдай проект у центрального стола."
en["teamAwaitSubmit"], ru["teamAwaitSubmit"] =
	"Both tasks are ready. The leader can hand over the project.",
	"Обе задачи готовы. Лидер может сдать проект."
en["teamProcessing"], ru["teamProcessing"] =
	"Confirming the saved contract…",
	"Подтверждаем сохранённый заказ…"
en["teamPaused"], ru["teamPaused"] =
	"Work resumes on the team's original server.",
	"Работу можно продолжить на исходном сервере команды."
en["teamClosed"], ru["teamClosed"] = "The contract is closed.", "Заказ закрыт."
en["teamBusy"], ru["teamBusy"] =
	"The team is saving. Try again shortly.",
	"Команда сохраняется. Попробуй чуть позже."
en["teamSubmitted"], ru["teamSubmitted"] =
	"The workshop is ready.", "Мастерская готова."
en["teamPaid"], ru["teamPaid"] =
	"Your project share has been paid.", "Твоя доля оплаты зачислена."
en["teamLastPay"], ru["teamLastPay"] =
	"Last project share · $%d · %d XP",
	"Доля за прошлый проект · $%d · %d опыта"
en["giftsTitle"], ru["giftsTitle"] = "Gifts", "Подарки"
en["giftUnlock"], ru["giftUnlock"] =
	"Finish your first room to send and receive gifts.",
	"Обустрой первую комнату, чтобы дарить и получать подарки."
en["giftNobody"], ru["giftNobody"] =
	"No other players on this server yet.",
	"На сервере пока нет других игроков."
en["giftChoosePlayer"], ru["giftChoosePlayer"] =
	"Who is the gift for?", "Кому отправить подарок?"
en["giftChooseItem"], ru["giftChooseItem"] =
	"Choose a new gift.", "Выбери подарок из магазина."
en["giftQuote"], ru["giftQuote"] =
	"%s for %s · $%d. We'll reserve this amount for 90 seconds.",
	"%s для %s · $%d. Сумма будет зарезервирована на 90 секунд."
en["giftSend"], ru["giftSend"] = "Confirm gift", "Подтвердить подарок"
en["giftChooseAgain"], ru["giftChooseAgain"] = "Choose again", "Выбрать заново"
en["giftFrom"], ru["giftFrom"] =
	"%s offers you a gift · %s", "%s дарит тебе подарок · %s"
en["giftAccept"], ru["giftAccept"] = "Accept gift", "Принять подарок"
en["giftDecline"], ru["giftDecline"] = "Decline", "Отклонить"
en["giftSending"], ru["giftSending"] =
	"Confirming the reservation…", "Подтверждаем резерв суммы…"
en["giftRetry"], ru["giftRetry"] = "Retry this gift", "Повторить отправку"
en["giftReceiving"], ru["giftReceiving"] =
	"Confirming the gift…", "Подтверждаем получение подарка…"
en["giftReserved"], ru["giftReserved"] =
	"%s for %s · $%d reserved.", "%s для %s · $%d в резерве."
en["giftArrived"], ru["giftArrived"] =
	"A gift is waiting in your phone.", "В телефоне ждёт подарок."
en["giftUnavailable"], ru["giftUnavailable"] =
	"The player or gift is unavailable. Try again shortly.",
	"Игрок или подарок сейчас недоступен. Попробуй чуть позже."
en["giftCannotBuy"], ru["giftCannotBuy"] =
	"This item or amount is unavailable.",
	"Предмет недоступен или не хватает денег."
en["giftCannotReceive"], ru["giftCannotReceive"] =
	"Could not accept. Check your inventory space and try again.",
	"Не удалось принять. Проверь место на складе и попробуй снова."
en["giftReceived"], ru["giftReceived"] =
	"The gift is in your furniture inventory.",
	"Подарок добавлен на склад мебели."
en["giftSent"], ru["giftSent"] =
	"Your gift was accepted.", "Твой подарок приняли."
en["giftClosed"], ru["giftClosed"] =
	"The gift offer has closed.", "Предложение подарка закрыто."
en["giftReturned"], ru["giftReturned"] =
	"The reserved dollars were returned.",
	"Зарезервированные доллары вернулись."
en["streetVisitPublic"], ru["streetVisitPublic"] =
	"Open for visits", "Открыто для гостей"
en["streetVisitFriends"], ru["streetVisitFriends"] =
	"Roblox friends only", "Для друзей Roblox"
en["streetVisitInviteOnly"], ru["streetVisitInviteOnly"] =
	"By invitation", "По приглашению"
en["visitHomeRules"], ru["visitHomeRules"] =
	"Change who can enter in Guests.", "Настрой вход в разделе «Гости»."
en["visitPolicy"], ru["visitPolicy"] =
	"Who can enter your home?", "Кто может войти домой?"
en["visitPrivate"], ru["visitPrivate"] =
	"Private · only you", "Закрыто · только ты"
en["visitFriends"], ru["visitFriends"] = "Roblox friends", "Друзья Roblox"
en["visitInviteOnly"], ru["visitInviteOnly"] = "By invitation", "По приглашению"
en["visitPublic"], ru["visitPublic"] =
	"Open to players on this server", "Открыто для игроков на сервере"
en["visitAt"], ru["visitAt"] = "Visiting %s", "В гостях у %s"
en["visitFrom"], ru["visitFrom"] = "%s invited you home", "%s приглашает в гости"
en["visitPlayer"], ru["visitPlayer"] = "Player", "Игрок"
en["visitAccept"], ru["visitAccept"] = "Accept invitation", "Принять приглашение"
en["visitDecline"], ru["visitDecline"] = "Decline", "Отклонить"
en["visitLeave"], ru["visitLeave"] = "Leave the apartment", "Выйти из квартиры"
en["visitInviteHelp"], ru["visitInviteHelp"] =
	"Invite someone from this server", "Пригласи игрока с этого сервера"
en["visitInvite"], ru["visitInvite"] = "Invite %s", "Пригласить %s"
en["visitKick"], ru["visitKick"] = "Ask %s to leave", "Попросить %s выйти"
en["visitUnlock"], ru["visitUnlock"] =
	"Finish the first room setup to host guests.",
	"Установи первый предмет дома, чтобы принимать гостей."
en["visitDenied"], ru["visitDenied"] =
	"You can't enter this apartment right now.",
	"Сейчас войти в эту квартиру нельзя."
en["visitFull"], ru["visitFull"] =
	"This apartment is full.", "В этой квартире уже три гостя."
en["visitArrived"], ru["visitArrived"] =
	"You're visiting. To leave, open Home → Guests.",
	"Ты в гостях. Выход — Дом → Гости."
en["visitLeft"], ru["visitLeft"] =
	"You left the apartment.", "Ты вышел из квартиры."
en["visitClosedNotice"], ru["visitClosedNotice"] =
	"Your visit has ended.", "Посещение завершено."
en["visitSaved"], ru["visitSaved"] =
	"Access settings saved.", "Настройки доступа сохранены."
en["visitSaveFailed"], ru["visitSaveFailed"] =
	"Access change could not be confirmed.",
	"Изменение доступа пока не подтверждено."
en["visitInvited"], ru["visitInvited"] =
	"You have an invitation. Open Home → Guests.",
	"Тебя пригласили. Открой Дом → Гости."
en["visitSent"], ru["visitSent"] =
	"Invitation sent for 90 seconds.", "Приглашение действует 90 секунд."
en["visitExpired"], ru["visitExpired"] =
	"The invitation expired.", "Срок приглашения истёк."
en["streetMyClient"], ru["streetMyClient"] = "My client", "Мой заказчик"
en["streetClientDoor"], ru["streetClientDoor"] = "Client", "Заказчик"
en["lightOn"], ru["lightOn"] = "Turn on", "Зажечь"
en["lightOff"], ru["lightOff"] = "Turn off", "Погасить"
ru["paintDrag"] = "Веди валик по стене"
en["paintProgress"] = "%s · %d%% / %d%% goal"
ru["paintProgress"] = "%s · %d%% / цель %d%%"
en["paintCovered"] = "Coverage ready — inspect your work"
ru["paintCovered"] = "Площадь готова — проверь результат"
en["paintWait"] = "Coverage ready — wait a moment, then inspect again"
ru["paintWait"] = "Площадь готова — подожди и проверь снова"
en["paintChecking"] = "Checking…"
ru["paintChecking"] = "Проверяем…"
en["paintSavingWall"] = "Saving wall…"
ru["paintSavingWall"] = "Сохраняем стену…"
en["paintCheckAgain"] = "Retry check"
ru["paintCheckAgain"] = "Проверить снова"
en["jobErrorDrying"] = "The area is covered. Wait a moment, then inspect again."
ru["jobErrorDrying"] =
	"Площадь покрыта. Подожди немного и проверь ещё раз."
en["paintMissing"] = "Fill the highlighted gaps, then inspect again"
ru["paintMissing"] =
	"Закрась выделенные пропуски и проверь снова"
en["inspectResult"] = "Inspect result"
ru["inspectResult"] = "Проверить результат"
en["leaveWork"] = "Leave work view"
ru["leaveWork"] = "Выйти из рабочего режима"
en["rose"] = "Rose"
ru["rose"] = "Розовый"
en["warmWhite"] = "Warm white"
ru["warmWhite"] = "Тёплый белый"
en["mint"] = "Mint"
ru["mint"] = "Мятный"
en["clientApartment"] = "Client"
ru["clientApartment"] = "Клиент"
en["noActiveRoute"] = "No active route"
ru["noActiveRoute"] = "Нет активного маршрута"
en["mapHint"] = "Your plot · yellow dot is you. The arrow points to the client."
ru["mapHint"] =
	"Твой участок · жёлтая точка — ты. Стрелка ведёт к клиенту."
en["jobErrorTooFar"] = "Go inside your client’s room, closer to the wall."
ru["jobErrorTooFar"] =
	"Зайди в комнату клиента и подойди к стене."
en["jobErrorColor"] = "The client requested warm white. You can choose again."
ru["jobErrorColor"] =
	"Клиент просит тёплый белый. Выбери цвет ещё раз."
en["jobErrorCoverage"] = "Fill the highlighted gaps until the coverage target, then inspect again."
ru["jobErrorCoverage"] =
	"Закрась подсвеченные пропуски до цели покрытия и проверь снова."
en["jobErrorRetry"] = "Continue a little slower; rejected strokes do not add coverage."
ru["jobErrorRetry"] =
	"Продолжай чуть медленнее: отклонённые мазки не добавляют покрытия."
en["jobErrorStale"] = "Work session changed. Open Jobs again."
ru["jobErrorStale"] =
	"Рабочая сессия изменилась. Открой Заказы снова."
en["jobErrorUnavailable"] = "Waiting for the profile. Your progress is protected."
ru["jobErrorUnavailable"] =
	"Ждём подтверждение профиля. Прогресс защищён."
en["jobErrorReviewSave"] = "Save delayed. Try the wall check again."
ru["jobErrorReviewSave"] =
	"Стена ещё не сохранена. Повтори проверку."
en["jobCheckpointRoute"] = "Checked walls are saved. Return to the client to continue."
ru["jobCheckpointRoute"] =
	"Проверенные стены сохранены. Вернись к заказчику, чтобы продолжить."
en["jobErrorRestart"] = "Work mode closed. Open Jobs after respawning."
ru["jobErrorRestart"] =
	"Рабочий режим закрыт. После возрождения открой «Заказы»."
en["saving"] = "Confirming progress…"
ru["saving"] = "Подтверждаем прогресс…"
en["arrived"] = "You’re here"
ru["arrived"] = "Ты на месте"
en["routeDistance"] = "%d studs away"
ru["routeDistance"] = "До цели: %d"
en["routeCompactAddressDistance"], ru["routeCompactAddressDistance"] =
	"№%d · %d studs", "№%d · %d до цели"
en["workWall"] = "WALL TO PAINT"
ru["workWall"] = "СТЕНА ДЛЯ ПОКРАСКИ"
en["useActionBelow"] = "Use the yellow button below"
ru["useActionBelow"] = "Жми жёлтую кнопку внизу"
en["goToClient"] = "Reach your client’s room"
ru["goToClient"] = "Дойди до комнаты клиента"
en["inspectHint"] = "You’re here. Press Inspect wall below to start."
ru["inspectHint"] = "Ты на месте. Нажми «Осмотреть стену» внизу."
en["prepareHint"] = "Press Lay protective film to protect the floor."
en["scrapeAction"] = "Scrape with spatula"
ru["scrapeAction"] = "Очистить шпателем"
en["oldFinish"] = "Old wall finish"
ru["oldFinish"] = "Старая отделка"
en["jobScrape"], ru["jobScrape"] = "Remove old finish", "Сними старую отделку"
en["scrapeBeaconHint"], ru["scrapeBeaconHint"] =
	"Hold E / prompt", "Удерживай E / кнопку"
en["scrapePlanHint"] =
	"Follow the marker to a brown patch. Face it and hold E (or its prompt). Clear all three, then protect the floor."
ru["scrapePlanHint"] =
	"Иди по указателю к коричневому участку. Посмотри на него и удерживай E (или кнопку). Очисти все три, затем укрой пол."
en["scrapeHint"] = "Follow the patch marker. Hold E / its prompt. Cleared %d/%d."
ru["scrapeHint"] =
	"Иди к метке участка. Удерживай E / кнопку. Снято %d/%d."
en["scrapeProgress"] = "Cleared %d / %d"
en["jobErrorPreparation"] =
	"Clear the three marked patches with the spatula before protecting the floor."
ru["jobErrorPreparation"] =
	"Сначала очисти шпателем три отмеченных участка, затем укрой пол."
ru["scrapeProgress"] = "Снято %d / %d"
en["viewPreparation"] = "Preparation plan"
ru["viewPreparation"] = "План подготовки"
ru["prepareHint"] =
	"Нажми «Постелить плёнку», чтобы защитить пол."
en["colorHint"] = "Choose the colour requested by this client."
ru["colorHint"] = "Выбери цвет, который просит этот клиент."
en["choosePaint"] = "Choose paint"
ru["choosePaint"] = "Выбрать краску"
en["paintHint"] = "Take the roller, then hold and drag across the wall."
ru["paintHint"] =
	"Возьми валик, затем зажми кнопку мыши и веди по стене."
en["readyHint"] = "Press Hand over the work below to receive your reward."
ru["readyHint"] =
	"Нажми «Сдать работу» внизу и получи награду."
en["openJobs"] = "Open jobs"
ru["openJobs"] = "Открыть заказы"
en["jobRouteHint"] =
	"Follow gold markers through doors. At the target, press the yellow action button."
ru["jobRouteHint"] =
	"Иди по золотым меткам через двери. У цели нажми жёлтую кнопку задания."
en["openMap"] = "Open route map"
ru["openMap"] = "Открыть карту маршрута"
en["shopTitle"] = "Furniture shop"
ru["shopTitle"] = "Магазин мебели"
en["inventoryTitle"] = "Your furniture"
ru["inventoryTitle"] = "Твоя мебель"
en["inventoryAll"], ru["inventoryAll"] = "%s · All", "%s · Всё"
en["inventoryStored"], ru["inventoryStored"] = "%s · Stored", "%s · На складе"
en["inventoryPlaced"], ru["inventoryPlaced"] = "%s · In room", "%s · В комнате"
en["emptyInventoryStored"] = "Nothing in storage. Check In room."
ru["emptyInventoryStored"] =
	"На складе пусто. Проверь раздел «В комнате»."
en["emptyInventoryPlaced"] = "No furniture placed yet. Choose a stored piece."
ru["emptyInventoryPlaced"] =
	"В комнате пока нет мебели. Выбери предмет со склада."
en["furnitureApp"] = "Furnish room"
ru["furnitureApp"] = "Обустроить"
en["showShopRoute"] = "Show route"
ru["showShopRoute"] = "Где магазин"
en["shopReady"] = "Choose an item. Prices come from the server."
ru["shopReady"] = "Выбери предмет для своей комнаты."
en["shopTravel"] = "Walk to the shop next to your home to buy furniture."
ru["shopTravel"] =
	"Для покупки дойди до магазина рядом с домом."
en["shopTitleLong"] = "Furniture for your first home"
ru["shopTitleLong"] = "Мебель для первого дома"
en["openShop"] = "Open shop"
ru["openShop"] = "Открыть"
en["buyItem"] = "Buy"
ru["buyItem"] = "Купить"
en["retryPurchase"] = "Retry purchase"
ru["retryPurchase"] = "Повторить"
en["purchasePending"] = "Confirming purchase. Please wait."
ru["purchasePending"] = "Подтверждаем покупку. Подожди ответа."
en["purchaseUncertain"] = "No reply yet. Retry checks this same purchase."
ru["purchaseUncertain"] =
	"Нет ответа. «Повторить» проверит ту же покупку."
en["purchaseBusy"] = "Confirming…"
ru["purchaseBusy"] = "Проверяем…"
en["openInventory"] = "Open inventory"
ru["openInventory"] = "Открыть склад"
en["inventoryHint"] = "Choose a piece to place or move."
ru["inventoryHint"] =
	"Выбери предмет для установки или переноса."
en["inventoryGoHome"] = "Return to your room to place furniture."
ru["inventoryGoHome"] = "Вернись в свою комнату для обустройства."
en["emptyInventory"] = "No furniture yet. Complete a painting order and visit the shop."
ru["emptyInventory"] =
	"Пока пусто. Выполни покраску и зайди в магазин."
en["itemStored"] = "in storage"
ru["itemStored"] = "на складе"
en["itemPlaced"] = "in your room"
ru["itemPlaced"] = "в комнате"
en["placeItem"] = "Place"
ru["placeItem"] = "Установить"
en["moveItem"] = "Move"
ru["moveItem"] = "Перенести"
en["storeItem"] = "Store"
ru["storeItem"] = "На склад"
en["buildHint"] = "Click or drag on the floor · Q/R rotate"
en["buildAngle"], ru["buildAngle"] = "%s · %d°", "%s · %d°"
en["buildGridCompact"], ru["buildGridCompact"] = "Grid", "Сетка"
en["buildFreeCompact"], ru["buildFreeCompact"] = "Free", "Своб."
en["buildConfirmCompact"], ru["buildConfirmCompact"] = "Done", "Готово"
en["buildWaitCompact"], ru["buildWaitCompact"] = "Wait", "Ждём"
en["buildRetryCompact"], ru["buildRetryCompact"] = "Retry", "Повтор"
en["touchFloor"] = "Tap or drag on the floor, then confirm"
ru["touchFloor"] =
	"Коснись или перетащи по полу, затем подтверди"
en["buildPassage"], ru["buildPassage"] = "PASSAGE", "ПРОХОД"
en["buildSpawn"], ru["buildSpawn"] = "SPAWN", "ПОЯВЛЕНИЕ"
ru["buildHint"] = "Кликни или перетащи по полу · Q/R — поворот"
en["gridMode"] = "Grid: 1 stud"
ru["gridMode"] = "Сетка: 1"
en["freeMode"] = "Free: 0.1 stud"
ru["freeMode"] = "Свободно: 0,1"
en["rotateItem"] = "Rotate"
ru["rotateItem"] = "Повернуть"
en["cancelBuild"] = "Cancel"
ru["cancelBuild"] = "Отмена"
en["cozy-sofa-v1"], ru["cozy-sofa-v1"] = "Cosy sofa", "Уютный диван"
en["floor-easel-v1"], ru["floor-easel-v1"] = "Artist's easel", "Напольный мольберт"
en["floor-planter-v1"], ru["floor-planter-v1"] = "Planter box", "Ящик с растениями"
en["cozy-sofa-v1Description"] = "A soft sofa for your own room. Sit down; jump to get up."
ru["cozy-sofa-v1Description"] =
	"Мягкий диван для своей комнаты. Можно сесть; прыжок поднимет персонажа."
en["floor-easel-v1Description"] =
	"An easel with a little painting. Decorative furniture for the floor."
ru["floor-easel-v1Description"] =
	"Мольберт с небольшой картиной. Декоративный предмет для установки на пол."
en["floor-planter-v1Description"] = "A wooden box of greenery to make a corner feel alive."
ru["floor-planter-v1Description"] =
	"Деревянный ящик с зеленью для уютного уголка."
en["homeHudBase"], ru["homeHudBase"] = "My room · %d/%d", "Моя комната · %d/%d"
en["homeHudCreative"], ru["homeHudCreative"] =
	"Rest & create · %d/%d", "Отдых и творчество · %d/%d"
en["homeHudReady"], ru["homeHudReady"] =
	"Your room is furnished", "Комната обустроена"
en["homeHudHint"], ru["homeHudHint"] =
	"Choose your next furnishing in the room plan.",
	"Выбери следующее улучшение в плане комнаты."
en["creativeCorner"], ru["creativeCorner"] =
	"Rest & create · optional", "Отдых и творчество · по желанию"
en["floor-plant-v1"] = "Floor plant"
ru["floor-plant-v1"] = "Напольное растение"
en["side-table-v1"] = "Side table"
ru["side-table-v1"] = "Приставной столик"
en["floor-lamp-v1"] = "Floor lamp"
ru["floor-lamp-v1"] = "Торшер"
en["firstPurchaseHint"] = "You earned your first reward. Visit the furniture shop next to home."
ru["firstPurchaseHint"] =
	"Первая награда твоя. Загляни в магазин мебели рядом с домом."
en["firstPlacementHint"] = "Your purchase is in storage. Return home and place it."
ru["firstPlacementHint"] =
	"Покупка на складе. Вернись домой и установи её."
en["homeErrorChecking"] = "Checking this position…"
ru["homeErrorChecking"] = "Проверяем позицию…"
en["homeErrorValid"] = "Valid position · confirm to save"
ru["homeErrorValid"] = "Можно установить · подтверди сохранение"
en["homeErrorBounds"] = "Keep the entire item inside your room."
ru["homeErrorBounds"] =
	"Предмет должен целиком помещаться в комнате."
en["homeErrorBlocked"] = "Keep the doorway, spawn and existing furniture clear."
ru["homeErrorBlocked"] =
	"Не перекрывай проход, место появления и мебель."
en["homeErrorCollision"] = "This overlaps another piece of furniture."
ru["homeErrorCollision"] = "Здесь уже стоит другой предмет."
en["homeErrorNotOwned"] = "Choose an item from your own inventory."
ru["homeErrorNotOwned"] = "Выбери предмет из своего инвентаря."
en["homeErrorStaleRevision"] = "Your room changed. Check the position again."
ru["homeErrorStaleRevision"] =
	"Комната изменилась. Проверь позицию снова."
en["homeErrorUnknownProduct"] = "This model version is unavailable. The item remains yours."
ru["homeErrorUnknownProduct"] =
	"Эта версия предмета недоступна. Покупка остаётся твоей."
en["homeErrorRoomVersion"] = "This room layout needs an update."
ru["homeErrorRoomVersion"] = "Эта планировка требует обновления."
en["homeErrorInvalidPose"] = "Choose a position on the floor."
ru["homeErrorInvalidPose"] = "Выбери место на полу."
en["homeErrorGoHome"] = "Return to your own room to edit."
ru["homeErrorGoHome"] = "Для обустройства вернись в свою комнату."
en["homeErrorGoShop"] = "Go inside the furniture shop, closer to the counter."
ru["homeErrorGoShop"] = "Зайди в магазин и подойди к прилавку."
en["homeErrorInsufficientFunds"] = "Not enough dollars. Complete another order."
ru["homeErrorInsufficientFunds"] =
	"Не хватает долларов. Выполни ещё один заказ."
en["homeErrorUnavailable"] = "Waiting for confirmed profile data."
ru["homeErrorUnavailable"] = "Ждём подтверждённые данные профиля."
en["homeErrorInventoryConflict"] = "Your inventory is full or changed."
ru["homeErrorInventoryConflict"] = "Инвентарь заполнен или изменился."
en["homeErrorLimitReached"] = "This action has reached a limit."
ru["homeErrorLimitReached"] = "Достигнут лимит операции."
en["homeErrorRestart"] = "Editor closed after respawning. Your furniture is safe."
ru["homeErrorRestart"] =
	"Редактор закрыт после возрождения. Мебель сохранена."
en["homeErrorAlreadyInWorkshop"] = "Already in your workshop. No second charge."
ru["homeErrorAlreadyInWorkshop"] =
	"Предмет уже в твоей мастерской. Повторного списания нет."
en["homeErrorBought"] = "Purchased! Return home and open Furnish room."
ru["homeErrorBought"] =
	"Куплено! Вернись домой и открой «Обустроить»."
en["homeErrorSaving"] = "Saving the room…"
ru["homeErrorSaving"] = "Сохраняем комнату…"
en["retryPlacement"] = "Retry placement"
ru["retryPlacement"] = "Повторить"
en["placementDelayed"] = "Confirmation is taking longer. Retry the same position safely."
ru["placementDelayed"] =
	"Ответ задерживается. Повтори установку в том же месте."
en["releaseFurniture"] = "Release to choose this spot, then confirm"
ru["releaseFurniture"] =
	"Отпусти для выбора места, затем подтверди"
en["clickFloor"] = "Click or drag on the floor, then confirm"
ru["clickFloor"] =
	"Кликни или перетащи по полу, затем подтверди"
en["resultTitle"] = "Work accepted"
en["contractSunroom"], ru["contractSunroom"] =
	"Sunroom refresh", "Солнечная комната"
en["briefSunroom"] =
	"Nina is making a sunny reading room. Protect the floor, paint the first wall warm white and the second mint, then inspect both. One payment for the whole room."
ru["briefSunroom"] =
	"Нина обустраивает светлую комнату для чтения. Укрой пол, покрась первую стену тёплым белым, вторую — мятным и проверь обе. Одна оплата за всю комнату."
en["contractAtelier"], ru["contractAtelier"] = "Artist's studio", "Студия художника"
en["briefAtelier"] =
	"Lev needs a calm studio for his paintings. Protect the floor, paint the first wall rose and the second warm white. Check both walls before handing in the whole job."
ru["briefAtelier"] =
	"Лев готовит уютную студию для своих картин. Укрой пол, покрась первую стену розовым, вторую — тёплым белым. Проверь обе стены и сдай работу целиком."
ru["resultTitle"] = "Работа принята"
en["resultBefore"] = "Before · sketch"
ru["resultBefore"] = "До · схема"
en["finishaccepted"], ru["finishaccepted"] =
	"Solid finish · %d%%", "Хороший финиш · %d%%"
en["finishexcellent"], ru["finishexcellent"] =
	"Excellent finish · %d%%", "Отличный финиш · %d%%"
en["finishperfect"], ru["finishperfect"] =
	"Perfect finish · %d%%", "Идеальный финиш · %d%%"
en["finishWallScores"], ru["finishWallScores"] =
	"Walls: %d%% / %d%% · weakest decides", "Стены: %d%% / %d%% · по худшей"
en["finishPaid"], ru["finishPaid"] =
	"Inspection passed. Payment confirmed.",
	"Проверка пройдена. Оплата подтверждена."
en["perfectTipOffer"] = "100%% on every wall: +$%d tip. Optional."
ru["perfectTipOffer"] =
	"100%% каждой стены: +$%d чаевых. Необязательно."
en["perfectTipPaid"] = "Base $%d + perfect tip $%d"
ru["perfectTipPaid"] = "Заказ $%d + чаевые $%d"
en["finishLegacy"] = "This older receipt has no saved wall preview. Its payment is confirmed."
ru["finishLegacy"] =
	"У старой квитанции нет схемы стен. Её оплата подтверждена."
en["paintOptional"], ru["paintOptional"] =
	"Ready · %d%% · Great: %d%%", "Можно сдать · %d%% · Отлично: %d%%"
en["paintExcellent"], ru["paintExcellent"] =
	"Excellent · %d%% · Perfect: %d%%", "Отлично · %d%% · Идеально: %d%%"
en["paintPerfect"], ru["paintPerfect"] =
	"Perfect · %d%% · Review to finish",
	"Идеально · %d%% · Проверь результат"
en["paintGapsShow"], ru["paintGapsShow"] = "Show gaps · %d", "Пропуски · %d"
en["paintGapsHide"], ru["paintGapsHide"] = "Hide gaps · %d", "Скрыть · %d"
en["jobTouchUp"], ru["jobTouchUp"] = "Touch up wall", "Доработать стену"
en["handoverTouchUpHint"] = "Touch up the wall in Jobs or show it to the client."
ru["handoverTouchUpHint"] =
	"Доработай стену в «Заказах» или покажи её заказчику."
en["nextSurfaceTouchUpHint"] = "Touch up the wall in Jobs or move on to the next wall."
ru["nextSurfaceTouchUpHint"] =
	"Доработай стену в «Заказах» или перейди ко второй."
en["paintNoGaps"], ru["paintNoGaps"] = "No gaps", "Без пропусков"
en["resultAfter"] = "After · accepted"
ru["resultAfter"] = "После · принято"
en["resultXP"] = "+%d painting XP"
ru["resultXP"] = "+%d опыта покраски"
en["resultAccepted"] = "Colour, preparation and coverage passed inspection. Payment confirmed."
ru["resultAccepted"] =
	"Цвет, подготовка и покрытие прошли проверку. Оплата подтверждена."
en["resultNext"] = "Use your earnings to buy furniture and make your room your own."
ru["resultNext"] =
	"Купи мебель на заработанные деньги и обустрой свою комнату."
en["resultContinue"] = "Continue"
ru["resultContinue"] = "Продолжить"
en["followRoute"] = "Follow route"
ru["followRoute"] = "К цели"
en["mapYou"] = "You"
ru["mapYou"] = "Ты"
en["mapNoJob"] = "Choose a job, a shop route, or Walk home in the phone."
ru["mapNoJob"] =
	"Выбери заказ, маршрут в магазин или «Дом пешком» в телефоне."
en["mapUnavailable"] = "Profile not confirmed"
ru["mapUnavailable"] = "Профиль не подтверждён"
en["floor-plant-v1Description"] = "A little greenery for a cosy room."
ru["floor-plant-v1Description"] = "Немного зелени для уютной комнаты."
en["floor-lamp-v1Description"] = "A tall lamp for a reading corner."
ru["floor-lamp-v1Description"] =
	"Высокий светильник для уголка чтения."
en["side-table-v1Description"] = "A small table for everyday things."
ru["side-table-v1Description"] = "Небольшой стол для нужных мелочей."
en["productSize"] = "%g × %g studs · floor"
ru["productSize"] = "%g × %g studs · на пол"
en["hideHints"] = "Hide hints"
ru["hideHints"] = "Скрыть подсказки"
en["showHints"] = "Show hints"
ru["showHints"] = "Показать подсказки"
en["homeErrorInvalidRequest"] = "This purchase could not be processed. Choose the item again."
ru["homeErrorInvalidRequest"] =
	"Не удалось обработать покупку. Выбери предмет заново."
en["homeErrorOperationConflict"] =
	"This request belongs to a different purchase. Check your inventory."
ru["homeErrorOperationConflict"] =
	"Запрос относится к другой покупке. Проверь склад."
en["profileErrorTitle"] = "Progress is protected"
ru["profileErrorTitle"] = "Прогресс защищён"
en["profileLoadingTitle"] = "Preparing your room"
ru["profileLoadingTitle"] = "Готовим твою комнату"
en["profileLoading"] = "Loading your profile and room. You can start when your character is ready."
ru["profileLoading"] =
	"Загружаем профиль и комнату. Можно будет начать, когда появится персонаж."
en["characterLoadingTitle"] = "Preparing your character"
ru["characterLoadingTitle"] = "Готовим персонажа"
en["characterLoading"] =
	"Your profile is ready. Waiting for your character to appear. You can leave through the Roblox menu."
ru["characterLoading"] =
	"Профиль готов. Ждём появления персонажа. Выйти можно через меню Roblox."
en["characterLoadingDelayed"] =
	"Your character is taking longer to load. You can wait or leave and rejoin."
ru["characterLoadingDelayed"] =
	"Персонаж загружается дольше обычного. Можно подождать или выйти и зайти снова."
en["characterLeaving"] = "Closing your session…"
ru["characterLeaving"] = "Завершаем сессию…"
en["profileRecoveringTitle"] = "Restoring your session"
ru["profileRecoveringTitle"] = "Восстанавливаем сессию"
en["profileRecovering"] =
	"Checking the same saved operation. Purchases and work are paused until your data is confirmed."
ru["profileRecovering"] =
	"Проверяем ту же сохранённую операцию. Покупки и работа приостановлены до подтверждения данных."
en["profileRetry"] = "Retry"
ru["profileRetry"] = "Повторить"
en["profileRetrying"] = "Checking…"
ru["profileRetrying"] = "Проверяем…"
en["profileRetryWait"] = "Please wait"
ru["profileRetryWait"] = "Подожди"
en["profileNoRetry"] = "Unavailable"
ru["profileNoRetry"] = "Недоступно"
en["profileExit"] = "Leave game"
ru["profileExit"] = "Выйти"
en["profileReasonUnavailable"] =
	"Your data is temporarily unavailable. Your money and items are protected. Wait and retry."
ru["profileReasonUnavailable"] =
	"Данные временно недоступны. Деньги и вещи защищены. Подожди и повтори загрузку."
en["profileReasonLocked"] = "Your profile is open in another session. Close it, wait, then retry."
ru["profileReasonLocked"] =
	"Профиль открыт в другой сессии. Закрой её, подожди и нажми «Повторить»."
en["profileReasonCorrupt"] =
	"Your profile could not be verified. No replacement data was saved. Leave and try again later."
ru["profileReasonCorrupt"] =
	"Не удалось проверить профиль. Новые данные не записаны. Выйди и зайди позже."
en["profileReasonSessionLost"] =
	"The data session has ended. Operations are paused for safety. Leave and rejoin."
ru["profileReasonSessionLost"] =
	"Сессия данных потеряна. Операции остановлены для безопасности. Выйди и зайди снова."
en["profileReasonRoomVersion"] =
	"This room version is not supported yet. Your items are unchanged. Please return later."
ru["profileReasonRoomVersion"] =
	"Эта версия комнаты пока не поддерживается. Предметы не изменены. Зайди позже."
en["profileReasonCharacterLoad"] = "Your character could not load. Your profile is safe. Try again."
ru["profileReasonCharacterLoad"] =
	"Не удалось загрузить персонажа. Профиль защищён. Попробуй ещё раз."
en["profileReasonConfiguration"] =
	"This version cannot load player data yet. Leave and try again later."
ru["profileReasonConfiguration"] =
	"Эта версия игры пока не может загрузить данные. Выйди и зайди позже."
en["profileReasonInvalidOwner"] = "Your account could not be verified. Leave and rejoin."
ru["profileReasonInvalidOwner"] =
	"Не удалось подтвердить аккаунт. Выйди и зайди снова."
en["contractTutorial"] = "First renovation"
en["offerPlanCaption"] = "Client's plan · illustration"
ru["offerPlanCaption"] = "Задумка клиента · схема"
ru["contractTutorial"] = "Первый ремонт"
en["contractMint"] = "Mint living room"
ru["contractMint"] = "Мятная гостиная"
en["contractRose"] = "Rose bedroom"
ru["contractRose"] = "Розовая спальня"
en["briefTutorial"] =
	"A first client needs a fresh warm-white wall. Inspect it, protect the floor and roll on the paint."
ru["briefTutorial"] =
	"Первому клиенту нужна стена тёплого белого цвета. Осмотри её, защити пол и покрась валиком."
en["briefMint"] =
	"Give this living room a calm mint finish. Choose the requested colour and leave no large gaps."
ru["briefMint"] =
	"Обнови гостиную в спокойном мятном цвете. Выбери нужную краску и не оставляй больших пропусков."
en["briefRose"] =
	"Scrape three worn patches, protect the floor, then paint the tall bedroom wall rose."
ru["briefRose"] =
	"Сними три участка старой отделки, укрой пол и покрась высокую стену спальни розовым."
en["contractAddress"] = "Client apartment · next building"
ru["contractAddress"] = "Квартира клиента · соседний дом"
en["paintSurfaceSizes"] = "Walls: %s"
ru["paintSurfaceSizes"] = "Стены: %s"
en["contractMaterial"] = "Requested colour: %s"
ru["contractMaterial"] = "Нужный цвет: %s"
en["contractReward"] = "$%d · +%d XP"
ru["contractReward"] = "$%d · +%d XP"
en["backOffers"] = "Back to jobs"
ru["backOffers"] = "К списку заказов"
en["acceptingJob"] = "Accepting…"
ru["acceptingJob"] = "Принимаем…"
en["offerLocked"] = "Not unlocked yet"
ru["offerLocked"] = "Пока недоступно"
en["offerReady"] = "Available · view details"
ru["offerReady"] = "Доступно · подробнее"
en["offerXPNeeded"] = "%d more painting XP to unlock"
ru["offerXPNeeded"] = "До открытия: ещё %d XP"
en["paintingExperience"] = "Painting mastery: %d XP"
ru["paintingExperience"] = "Мастерство маляра: %d XP"
en["wideRollerGoal"] = "Wide roller unlocks in %d XP"
ru["wideRollerGoal"] = "До широкого валика: %d XP"
en["wideRollerUnlocked"] = "Wide roller unlocked"
ru["wideRollerUnlocked"] = "Широкий валик открыт"
en["offerWaiting"] = "Waiting for confirmed job offers…"
ru["offerWaiting"] = "Ждём подтверждённые предложения…"
en["offerFilterAll"] = "All jobs"
ru["offerFilterAll"] = "Все заказы"
en["offerFilterAvailable"] = "Available (%d)"
ru["offerFilterAvailable"] = "Доступные (%d)"
en["offerNoAvailable"] = "No jobs available yet. Check All jobs for requirements."
ru["offerNoAvailable"] =
	"Доступных заказов пока нет. Условия открытия есть в полном списке."
en["offerQuick"] = "Quick · 1 wall"
ru["offerQuick"] = "Быстрый · 1 стена"
en["offerStandard"] = "Standard · 1 wall"
ru["offerStandard"] = "Стандартный · 1 стена"
en["offerAdvanced"] = "Advanced · 2 walls"
ru["offerAdvanced"] = "Продвинутый · 2 стены"
en["offerPaintType"] = "Painting · %s"
ru["offerPaintType"] = "Покраска · %s"
en["offerProtectFloor"] = "Preparation: protect the floor"
ru["offerProtectFloor"] = "Подготовка: укрыть пол"
en["offerScrapeAndProtect"] = "Preparation: scrape 3 patches and protect the floor"
ru["offerScrapeAndProtect"] =
	"Подготовка: очистить 3 участка и укрыть пол"
en["offerPaintInspect"], ru["offerPaintInspect"] =
	"Inspect the wall", "Осмотреть стену"
en["offerPaintProtect"], ru["offerPaintProtect"] = "Cover the floor", "Укрыть пол"
en["offerPaintClean"], ru["offerPaintClean"] =
	"Scrape 3 patches, cover the floor", "Очистить 3 участка, укрыть пол"
en["offerPaintChoose"], ru["offerPaintChoose"] =
	"Choose roller and paint", "Выбрать валик и краску"
en["offerPaintRoll"], ru["offerPaintRoll"] = "Paint the wall", "Покрасить стену"
en["offerPaintCheck"], ru["offerPaintCheck"] =
	"Check the result", "Проверить результат"
en["offerPaintChooseWall"], ru["offerPaintChooseWall"] =
	"Choose roller and paint — wall %d",
	"Выбрать валик и краску — стена %d"
en["offerPaintRollWall"], ru["offerPaintRollWall"] =
	"Paint wall %d", "Покрасить стену %d"
en["offerPaintCheckWall"], ru["offerPaintCheckWall"] =
	"Check wall %d", "Проверить стену %d"
en["offerPaintHandover"], ru["offerPaintHandover"] = "Hand over the order", "Сдать заказ"
en["offerPaintCleanCover"], ru["offerPaintCleanCover"] =
	"Scrape 3 patches, cover chair and floor",
	"Очистить 3 участка, укрыть кресло и пол"
en["offerScrapeCoverAndProtect"], ru["offerScrapeCoverAndProtect"] =
	"Preparation: scrape 3 patches, cover chair and floor",
	"Подготовка: очистить 3 участка, укрыть кресло и пол"
en["coverPickupTitle"], ru["coverPickupTitle"] =
	"Collect protective cloth", "Взять защитную ткань"
en["coverApplyTitle"], ru["coverApplyTitle"] = "Cover the chair", "Укрыть кресло"
en["coverCloth"], ru["coverCloth"] = "Protective cloth", "Защитная ткань"
en["coverChair"], ru["coverChair"] = "Client's chair", "Кресло клиента"
en["coverPickupHint"], ru["coverPickupHint"] =
	"Follow the marker to collect cloth, then cover the chair.",
	"Следуй к ткани по указателю, затем укрой кресло."
en["coverApplyHint"], ru["coverApplyHint"] =
	"Bring the cloth to the chair and cover it before protecting the floor.",
	"Подойди к креслу с тканью и укрой его, затем защити пол."
en["coverUnavailableHint"], ru["coverUnavailableHint"] =
	"Preparation object unavailable. Cancel and restart this order if it does not return.",
	"Предмет подготовки недоступен. Если он не появится, откажись от заказа и начни заново."
en["offerPrimeFirstWall"], ru["offerPrimeFirstWall"] =
	"Prime repaired areas — wall 1",
	"Загрунтовать очищенные участки — стена 1"
en["primerApply"], ru["primerApply"] = "Apply primer", "Нанести грунтовку"
en["primerCheck"], ru["primerCheck"] = "Check primer", "Проверить грунтовку"
en["primerChecking"], ru["primerChecking"] =
	"Checking primer…", "Проверяем грунтовку…"
en["primerCheckAgain"], ru["primerCheckAgain"] =
	"Check primer again", "Проверить грунтовку снова"
en["primerProgress"], ru["primerProgress"] = "Primer · %d/%d", "Грунтовка · %d/%d"
en["primerCheckReady"], ru["primerCheckReady"] =
	"Check primer · %d/%d", "Проверь грунтовку · %d/%d"
en["primerWaiting"], ru["primerWaiting"] =
	"Waiting for primer areas…", "Уточняем участки грунтовки…"
en["primerHint"], ru["primerHint"] =
	"Prime the marked repaired areas.",
	"Загрунтуй отмеченные очищенные участки."
en["primerMissingHint"], ru["primerMissingHint"] =
	"Cover every highlighted repaired area.",
	"Закрась все отмеченные очищенные участки."
en["primerReviewHint"], ru["primerReviewHint"] =
	"Check the primer, then choose the requested paint.",
	"Проверь грунтовку, затем выбери нужную краску."
en["coatOneApply"], ru["coatOneApply"] = "Apply coat 1", "Нанести слой 1"
en["coatTwoApply"], ru["coatTwoApply"] = "Apply coat 2", "Нанести слой 2"
en["coatOneCheck"], ru["coatOneCheck"] = "Check coat 1", "Проверить слой"
en["coatOneChecking"], ru["coatOneChecking"] =
	"Checking coat 1…", "Проверяем слой…"
en["coatOneCheckAgain"], ru["coatOneCheckAgain"] =
	"Check coat again", "Проверить снова"
en["coatOneProgress"], ru["coatOneProgress"] = "Coat 1/2 · %d/%d", "Слой 1/2 · %d/%d"
en["coatOneCheckReady"], ru["coatOneCheckReady"] =
	"Check coat 1 · %d/%d", "Проверь слой 1 · %d/%d"
en["coatTwoLabel"], ru["coatTwoLabel"] = "Coat 2/2", "Слой 2/2"
en["coatWaiting"], ru["coatWaiting"] = "Waiting for coat details…", "Уточняем слой…"
en["coatOneHint"], ru["coatOneHint"] =
	"Cover the whole wall before the second coat.",
	"Покрой всю стену перед вторым слоем."
en["coatOneReviewHint"], ru["coatOneReviewHint"] =
	"Check the first coat, then apply coat 2.",
	"Проверь первый слой, затем нанеси второй."
en["coatTwoHint"], ru["coatTwoHint"] =
	"Apply coat 2, then check the finish.",
	"Нанеси второй слой и проверь покрытие."
en["offerCoatOne"], ru["offerCoatOne"] =
	"Wall 2: apply coat 1", "Стена 2: нанести слой 1"
en["offerCoatOneCheck"], ru["offerCoatOneCheck"] =
	"Check coat 1 (100%)", "Проверить слой 1 (100%)"
en["offerCoatTwo"], ru["offerCoatTwo"] =
	"Wall 2: apply coat 2", "Стена 2: нанести слой 2"
en["basicRoller"] = "Standard roller"
ru["basicRoller"] = "Обычный валик"
en["wideRoller"] = "Wide roller"
ru["wideRoller"] = "Широкий валик"
en["wideUnlockedResult"] = "New tool unlocked: wide roller!"
ru["wideUnlockedResult"] =
	"Открыт новый инструмент: широкий валик!"
en["toolSelected"] = "(selected)"
ru["toolSelected"] = "(выбран)"
en["colorRetry"] = "You can choose again."
ru["colorRetry"] = "Можно выбрать заново."
en["jobErrorOfferLocked"] = "Earn more painting XP to unlock this contract."
ru["jobErrorOfferLocked"] =
	"Для этого заказа нужно больше опыта маляра."
en["jobErrorUnknownOffer"] = "This offer is unavailable. Open the job list again."
ru["jobErrorUnknownOffer"] =
	"Это предложение недоступно. Открой список заказов заново."
en["jobErrorToolLocked"] = "This roller is not available for this step or mastery level."
ru["jobErrorToolLocked"] =
	"Этот валик недоступен на этом этапе или уровне мастерства."
en["jobErrorRollerUnavailable"] =
	"Could not get the roller. Check your balance and the current job."
ru["jobErrorRollerUnavailable"] =
	"Валик сейчас недоступен. Проверь баланс и текущий заказ."
en["proRoller"] = "Professional roller"
ru["proRoller"] = "Профессиональный валик"
en["rentProRoller"] = "Rent for this job · $%d"
ru["rentProRoller"] = "Аренда на заказ · $%d"
en["buyProRoller"] = "Buy pro roller · $%d"
ru["buyProRoller"] = "Купить профвалик · $%d"
en["rentApartment"] = "Alcove apartment · a separate layout with space for your furniture."
ru["rentApartment"] =
	"Квартира с нишей · отдельная планировка и место для твоей мебели."
en["rentTime"] = "Alcove apartment · %d min of play left before renewal."
ru["rentTime"] = "Квартира с нишей · до продления %d мин игры."
en["rentGrace"] = "Renewal window · %d min of play left. Your layout is saved if time runs out."
ru["rentGrace"] =
	"На продление осталось %d мин игры. Расстановка сохранится по окончании срока."
en["rentReturned"] = "Back in your free dorm. Rent again to restore the apartment layout."
ru["rentReturned"] =
	"Снова в бесплатной комнате. Следующая аренда восстановит квартиру."
en["rentPay"] = "Rent apartment · $%d for %d min of play"
ru["rentPay"] = "Снять квартиру · $%d за %d мин игры"
en["rentRenew"] = "Renew · $%d for %d min of play"
ru["rentRenew"] = "Продлить · $%d за %d мин игры"
en["rentNeed"] = "Earn $%d more to rent"
ru["rentNeed"] = "Для аренды заработай ещё $%d"
en["rentOffer"] = "$%d for %d min of play"
ru["rentOffer"] = "$%d за %d мин игры"
en["rentCompare"] = "Compare layouts"
ru["rentCompare"] = "Сравнить планировки"
en["rentCloseComparison"] = "Hide layouts"
ru["rentCloseComparison"] = "Скрыть планировки"
en["rentDormPlan"] = "Free dorm"
ru["rentDormPlan"] = "Общежитие"
en["rentApartmentPlan"] = "Alcove apartment"
ru["rentApartmentPlan"] = "Квартира с нишей"
en["rentNiche"] =
	"The apartment frees the dorm bed area for furniture. Keep the dark passage clear."
ru["rentNiche"] =
	"В квартире место кровати свободно для мебели. Тёмный проход оставь свободным."
en["rentNoticeGrace"] = "Apartment renewal is available in Room plan."
ru["rentNoticeGrace"] = "Квартиру можно продлить в плане комнаты."
en["rentNoticeReturned"] = "Lease ended. The apartment layout is saved. Your free dorm is ready."
ru["rentNoticeReturned"] =
	"Аренда закончилась. Квартира сохранена, бесплатная комната доступна."
en["homeErrorRentTraining"] = "Place your first piece of furniture to unlock renting."
ru["homeErrorRentTraining"] =
	"Установи первый предмет мебели, чтобы открыть аренду."
en["homeErrorRentActive"] = "The current rental is still active."
ru["homeErrorRentActive"] = "Текущий срок аренды ещё действует."
en["roomPlan"] = "Room plan"
ru["roomPlan"] = "План комнаты"
en["roomPlanProgress"] = "Furnished: %d / %d"
ru["roomPlanProgress"] = "Обустроено: %d / %d"
en["roomPlanOptional"] = "Optional ideas for your room. Place items to complete them."
ru["roomPlanOptional"] =
	"Идеи по желанию. Установи предметы, чтобы выполнить план."
en["greenHome"] = "A little greenery"
ru["greenHome"] = "Немного зелени"
en["readingCorner"] = "A reading corner"
ru["readingCorner"] = "Уголок для чтения"
en["homeStorage"] = "A place for your books"
ru["homeStorage"] = "Место для книг"
en["roomGoalComplete"] = "Ready"
ru["roomGoalComplete"] = "Готово"
en["reading-chair-v1"] = "Reading chair"
ru["reading-chair-v1"] = "Кресло для чтения"
en["reading-chair-v1Description"] = "A soft chair you can sit in. Jump to get up."
ru["reading-chair-v1Description"] =
	"Мягкое кресло с сиденьем. Прыгни, чтобы встать."
en["bookcase-v1"] = "Bookcase"
ru["bookcase-v1"] = "Книжный шкаф"
en["bookcase-v1Description"] = "Warm wooden shelves with a colourful book collection."
ru["bookcase-v1Description"] =
	"Деревянные полки с коллекцией разноцветных книг."
en["residentNina"] = "Nina"
ru["residentNina"] = "Нина"
en["residentMila"] = "Mila"
ru["residentMila"] = "Мила"
en["residentLev"] = "Leo"
ru["residentLev"] = "Лев"
en["clientResident"] = "Client"
ru["clientResident"] = "Заказчик"
en["talkClient"] = "Talk"
ru["talkClient"] = "Поговорить"
en["meetClient"] = "Meet the client"
ru["meetClient"] = "Поговорить с клиентом"
en["handoverClient"] = "Show the client"
ru["handoverClient"] = "Показать заказчику"
en["meetClientHint"] = "Meet the resident by the wall. They will explain the job."
ru["meetClientHint"] =
	"Подойди к жителю у стены. Он расскажет о работе."
en["handoverClientHint"] = "Show the finished wall to the client and confirm the handover."
ru["handoverClientHint"] =
	"Покажи готовую стену заказчику и подтверди сдачу."
en["residentWelcome"] =
	"Welcome! I would like to refresh this wall. Inspect it first, then protect the floor and choose my requested colour."
ru["residentWelcome"] =
	"Привет! Хочу обновить эту стену. Сначала осмотри её, затем защити пол и выбери указанный цвет."
en["residentProtect"] =
	"Please protect the floor before painting. The furniture is out of your way."
ru["residentProtect"] =
	"Перед покраской защити пол. Мебель не мешает работе."
en["residentColour"] =
	"Choose the colour listed below. You can change a mistaken choice without a penalty."
ru["residentColour"] =
	"Выбери цвет, указанный ниже. Ошибочный выбор можно исправить без штрафа."
en["residentWorking"] = "Take your time with the roller. Cover the gaps, then review your work."
ru["residentWorking"] =
	"Спокойно пройди стену валиком. Закрась пропуски, затем проверь результат."
en["residentReview"] =
	"Ready to show your work? Confirm the handover and I will pay once the checks pass."
ru["residentReview"] =
	"Готов показать работу? Подтверди сдачу — после проверки получишь оплату."
en["residentThanks"] =
	"Thank you! This room feels fresh again. Your payment has been confirmed. Enjoy furnishing your own home!"
ru["residentThanks"] =
	"Спасибо! Комната стала уютнее. Оплата подтверждена. Теперь можно обустроить свой дом!"
en["residentReward"] = "Contract reward: $%d"
ru["residentReward"] = "Награда по заказу: $%d"
en["closeClient"] = "Back to the room"
ru["closeClient"] = "Вернуться в комнату"
en["firstSteps"] = "First steps"
ru["firstSteps"] = "Первые шаги"
en["guideWaiting"] = "Waiting for confirmed progress…"
ru["guideWaiting"] = "Ждём подтверждённый прогресс…"
en["guideWaitAction"] = "Please wait"
ru["guideWaitAction"] = "Подожди"
en["guideCount"] = "First cycle: %d / %d steps completed"
ru["guideCount"] = "Первый цикл: пройдено %d из %d шагов"
en["guideNextTitle"], ru["guideNextTitle"] = "What’s next?", "Что дальше?"
en["guideFreedom"] = "Choose a job or keep furnishing your room."
ru["guideFreedom"] = "Выбери работу или обустрой комнату."
en["guidePainting"] = "Painting jobs"
ru["guidePainting"] = "Заказы на покраску"
en["guideWorkshop"] = "Find the assembly desk"
ru["guideWorkshop"] = "К столу сборки"
en["guidePaintingChoice"], ru["guidePaintingChoice"] =
	"Paint a new wall", "Покрась\nновую стену"
en["guideWorkshopChoice"], ru["guideWorkshopChoice"] =
	"Build and test\na stool", "Собери и проверь\nтабурет"
en["guideCourier"], ru["guideCourier"] = "Parcel delivery", "Доставка посылки"
en["guideCourierChoice"], ru["guideCourierChoice"] =
	"Deliver by bike", "Вези посылку\nна велосипеде"
en["guideRepair"], ru["guideRepair"] = "Door repair", "Ремонт двери"
en["guideRepairChoice"], ru["guideRepairChoice"] =
	"Find the fault\nand test the door", "Найди поломку\nи проверь дверь"
en["guideReviewSteps"], ru["guideReviewSteps"] =
	"Review the tutorial", "Посмотреть обучение"
en["guideActivityUnavailable"], ru["guideActivityUnavailable"] =
	"This worksite is loading. Try again in a moment.",
	"Место работы загружается. Попробуй ещё раз."
en["workshopDesk"] = "Assembly desk"
ru["workshopDesk"] = "Стол сборки"
en["workshopPrompt"] = "Use the prompt at the desk"
ru["workshopPrompt"] = "Удерживай кнопку у стола"
en["workshopWalk"] = "Follow the arrow to the desk in your room."
ru["workshopWalk"] =
	"Иди по стрелке к письменному столу в своей комнате."
en["stopWorkshopRoute"] = "Hide route"
ru["stopWorkshopRoute"] = "Скрыть маршрут"
en["guideAllSteps"] = "All steps"
ru["guideAllSteps"] = "Все шаги"
en["guideDone"] = "Completed"
ru["guideDone"] = "Пройдено"
en["guideNow"] = "Your next step"
ru["guideNow"] = "Следующий шаг"
en["guideLater"] = "You can read ahead"
ru["guideLater"] = "Можно прочитать заранее"
en["guideDoneReview"] = "Already completed. Reading this does not reset progress."
ru["guideDoneReview"] =
	"Уже пройдено. Просмотр не сбрасывает прогресс."
en["guideReturnJob"] = "Return to the job"
ru["guideReturnJob"] = "Вернуться к заказу"
en["guideJob"] = "Choose a job"
ru["guideJob"] = "Выбрать заказ"
en["guideMeet"] = "Meet and inspect"
ru["guideMeet"] = "Познакомиться и осмотреть"
en["guidePrepare"] = "Prepare the room"
ru["guidePrepare"] = "Подготовить комнату"
en["guidePaint"] = "Paint and review"
ru["guidePaint"] = "Покрасить и проверить"
en["guidePay"] = "Hand over the work"
ru["guidePay"] = "Сдать работу"
en["guideBuy"] = "Buy furniture"
ru["guideBuy"] = "Купить мебель"
en["guidePlace"] = "Furnish your home"
ru["guidePlace"] = "Обустроить свой дом"
en["guideJobDetail"] =
	"Press %s or HOME, then Jobs. Read a card's colour and reward before accepting. Accepting a job does not pay you yet."
ru["guideJobDetail"] =
	"Нажми %s или ДОМ, затем Заказы. Прочитай цвет и награду в карточке и прими заказ. Само принятие ещё не даёт денег."
en["guideMeetDetail"] =
	"Follow the arrow to the resident. Talk using the yellow action or E, then choose Inspect wall. You must be close and have a clear view."
ru["guideMeetDetail"] =
	"Иди по стрелке к жителю. Поговори жёлтой кнопкой или E, затем выбери осмотр стены. Нужно подойти близко, без стены между вами."
en["guidePrepareDetail"] =
	"Lay protective film. Open the paint palette, choose your roller and the requested colour. You can correct a wrong colour without a fine."
ru["guidePrepareDetail"] =
	"Постели плёнку. Открой палитру, выбери валик и нужный цвет. Ошибочную краску можно исправить без штрафа."
en["guidePaintDetail"] =
	"Hold and move the roller across the wall. Fill gaps, then Review. You can leave the work view and continue; after death, prepare again."
ru["guidePaintDetail"] =
	"Зажми и веди валик по стене. Закрась пропуски и проверь результат. Можно выйти из рабочего вида и продолжить; после смерти нужна новая подготовка."
en["guidePayDetail"] =
	"Show the checked wall to the resident and confirm the handover. The server pays once; the result shows confirmed dollars and XP."
ru["guidePayDetail"] =
	"Покажи проверенную стену жителю и подтверди сдачу. Сервер платит один раз; итог показывает подтверждённые доллары и опыт."
en["guideBuyDetail"] =
	"Open the furniture shop and use Show shop to walk to the counter. Choose an affordable item. Wait for ownership confirmation before opening inventory."
ru["guideBuyDetail"] =
	"Открой магазин и нажми «Где магазин», чтобы дойти до прилавка. Выбери доступный предмет. После подтверждения покупки открой склад."
en["guidePlaceDetail"] =
	"Open inventory and return home. Choose Place, point at the floor, then confirm a valid position. Grid/Free and rotation help you arrange your room."
ru["guidePlaceDetail"] =
	"Открой склад и вернись домой. Выбери предмет, укажи место на полу и подтверди допустимую позицию. Используй сетку, свободный режим и поворот."
en["contractDuo"] = "Two-tone living room"
ru["contractDuo"] = "Гостиная в двух цветах"
en["briefDuo"] =
	"Scrape three worn patches and protect the floor. Paint mint, then rose. One payment for both walls."
ru["briefDuo"] =
	"Сними три участка старой отделки и укрой пол. Затем мятная и розовая стены. Одна выплата за обе."
en["nextSurface"] = "Start the second wall"
ru["nextSurface"] = "Ко второй стене"
en["jobSurfaceReady"] = "First wall accepted · 1 / 2"
ru["jobSurfaceReady"] = "Первая стена принята · 1 / 2"
en["nextSurfaceHint"] =
	"The first wall passed. Start the second, choose rose and paint it. Payment follows both walls."
ru["nextSurfaceHint"] =
	"Первая стена проверена. Перейди ко второй, выбери розовый и покрась. Оплата — за обе."
en["residentNextWall"] =
	"The mint wall looks good! Now paint the side wall rose. I will pay for both walls together at handover."
ru["residentNextWall"] =
	"Мятная стена готова! Теперь покрась боковую в розовый. За обе стены заплачу вместе при сдаче."
en["surfaceProgress"] = "Wall %d / %d"
ru["surfaceProgress"] = "Стена %d / %d"
en["resultAfterDuo"] = "After · 2 walls"
ru["resultAfterDuo"] = "После · 2 стены"
en["resultAcceptedDuo"] =
	"Both colours and walls passed inspection. One payment confirmed for the whole contract."
ru["resultAcceptedDuo"] =
	"Оба цвета и обе стены прошли проверку. Подтверждена одна оплата за весь заказ."
en["storePending"] = "Returning this item to inventory…"
ru["storePending"] = "Возвращаем предмет на склад…"
en["storeUncertain"] = "Confirmation is taking longer. Retry the same item."
ru["storeUncertain"] =
	"Ответ задерживается. Повтори возврат того же предмета."
en["storeBusy"] = "Saving…"
ru["storeBusy"] = "Подождите"
en["retryStore"] = "Retry"
ru["retryStore"] = "Повторить"
en["homeErrorStored"] = "Item returned to inventory. It is still yours."
ru["homeErrorStored"] = "Предмет на складе. Он по-прежнему твой."
en["routeFinding"] = "Finding a path…"
ru["routeFinding"] = "Ищем путь…"
en["routeUnavailable"] = "Path unavailable"
ru["routeUnavailable"] = "Нет маршрута"
en["followPath"] = "Follow the gold marker"
ru["followPath"] = "Иди к золотой метке"
en["stopShopRoute"] = "Stop route"
ru["stopShopRoute"] = "Убрать маршрут"
en["goToShop"] = "Go to the furniture shop"
ru["goToShop"] = "Иди в мебельный магазин"
en["shopRouteHint"] =
	"Follow gold markers through the shop door. At the counter, open the catalogue."
ru["shopRouteHint"] =
	"Иди по золотым меткам через дверь магазина. У прилавка открой каталог."
en["shopArrivalHint"] =
	"You can shop here. Open the catalogue and choose an item; nothing is bought automatically."
ru["shopArrivalHint"] =
	"Ты в магазине. Открой каталог и выбери предмет; покупку нужно подтвердить."
en["mapShop"] = "Shop"
ru["mapShop"] = "Магазин"
en["arrivedShop"] = "At the furniture shop"
ru["arrivedShop"] = "Ты в магазине"
en["walkHome"] = "Walk home"
ru["walkHome"] = "Дом пешком"
en["stopHomeRoute"] = "Stop route"
ru["stopHomeRoute"] = "Снять маршрут"
en["alreadyHome"] = "At home"
ru["alreadyHome"] = "Уже дома"
en["goToHome"] = "Walk to your home"
ru["goToHome"] = "Иди домой"
en["arrivedHome"] = "You're home"
ru["arrivedHome"] = "Ты дома"
en["homeRouteHint"] = "Follow the gold markers through your front door. Then open the room plan."
ru["homeRouteHint"] =
	"Иди по золотым меткам через дверь своего дома. Затем открой план комнаты."
en["homeArrivalHint"] =
	"Open the room plan to choose furniture to place. Your order is still available in Jobs."
ru["homeArrivalHint"] =
	"Открой план комнаты и выбери мебель для установки. Заказ остаётся в разделе «Заказы»."
en["mapHomeGoal"] = "Home: goal"
ru["mapHomeGoal"] = "Цель: дом"
en["masteryNext"] = "Next: %s · %d XP"
ru["masteryNext"] = "Далее: %s · ещё %d XP"
en["masteryAll"] = "All %d orders unlocked"
ru["masteryAll"] = "Открыты все заказы: %d"
en["contractDuoShort"] = "Two walls"
ru["contractDuoShort"] = "Две стены"
en["masteryOpened"] = "New order: %s"
ru["masteryOpened"] = "Новый заказ: %s"
en["masteryView"] = "View an order"
ru["masteryView"] = "Посмотреть заказ"
en["masteryRepeatHint"] =
	"All current orders are open. Choose a repair or keep decorating your room."
ru["masteryRepeatHint"] =
	"Все текущие заказы открыты. Выбери ремонт или продолжай обустраивать комнату."
local Strings = {}
en["roomPlanFinished"] = "All room goals complete. Choose another repair."
ru["roomPlanFinished"] =
	"Все цели готовы. Можно выбрать новый ремонт."
en["abandonTitle"] = "Abandon this order?"
ru["abandonTitle"] = "Отказаться от заказа?"
en["abandonWarning"] =
	"Work on this order will be reset.\nYour money and furniture stay with you.\nUnfinished work does not pay a reward."
ru["abandonWarning"] =
	"Выполнение этого заказа будет сброшено.\nДеньги и мебель сохранятся.\nЗа незавершённую работу награды нет."
en["abandonKeep"] = "Return to order"
ru["abandonKeep"] = "Вернуться к заказу"
en["abandonConfirm"] = "Abandon order"
ru["abandonConfirm"] = "Отказаться"
en["abandonPendingTitle"] = "Confirming cancellation"
ru["abandonPendingTitle"] = "Проверяем отказ"
en["abandonPendingHint"] =
	"Waiting for confirmation. You can close this window.\nIf it takes longer, retry checks this same order. New orders wait until this is resolved."
ru["abandonPendingHint"] =
	"Ждём подтверждения. Это окно можно закрыть.\nПри задержке повтор проверит тот же заказ. Новые заказы пока недоступны."
en["abandonClose"] = "Close"
ru["abandonClose"] = "Закрыть"
en["abandonRetry"] = "Retry cancellation"
ru["abandonRetry"] = "Повторить отказ"
en["roomBudgetCost"] = "Placed %d/%d · To buy $%d"
ru["roomBudgetCost"] = "Поставлено %d/%d · Докупить $%d"
en["roomBudgetNeed"] = "Still needed: $%d"
ru["roomBudgetNeed"] = "Не хватает: $%d"
en["roomBudgetStored"] = "All bought — arrange your furniture"
ru["roomBudgetStored"] = "Всё куплено — расставь мебель"
en["roomBudgetReady"] = "Enough for the remaining furniture"
ru["roomBudgetReady"] = "Хватит на недостающую мебель"
en["roomBudgetEarn"] = "Find work for this goal"
ru["roomBudgetEarn"] = "Найти работу для этой цели"
en["kitAccept"] = "Take stool order"
ru["kitAccept"] = "Взять заказ на табурет"
en["kitOffer"] = "Stool · $%d + $%d for a clean build"
ru["kitOffer"] = "Табурет · $%d и $%d без ошибок"
en["kitTitle"] = "Stool kit"
ru["kitTitle"] = "Комплект табурета"
en["kitLocation"] = "Furniture kits at your desk · Parcel delivery at the POST stand outside."
ru["kitLocation"] =
	"Мебель — за столом. Доставка посылок — у стойки POST перед домом."
en["kitUnpack"] = "Unpack kit"
ru["kitUnpack"] = "Распаковать коробку"
en["kitPlan"] = "Open the four-leg plan"
ru["kitPlan"] = "Развернуть схему"
en["kitLeg"] = "Pick the drilled leg"
ru["kitLeg"] = "Взять ножку с отверстием"
en["kitOffcut"] = "Pick the offcut"
ru["kitOffcut"] = "Взять обрезок"
en["kitFit"] = "Fit leg in marked socket"
ru["kitFit"] = "Вставить в гнездо"
en["kitPress"] = "Fit and fasten with press"
ru["kitPress"] = "Посадить и закрепить прессом"
en["careerPressGoal"] = "Bench press · deliver a stool, shelf and cabinet (%d/3)."
ru["careerPressGoal"] =
	"Для пресса сдай табурет, полку и тумбу (%d/3)."
en["careerPressEarned"] = "Bench press unlocked · fit and fasten a joint in one hold."
ru["careerPressEarned"] =
	"Пресс открыт · посадка и крепление за одно удержание."
en["kitHex"] = "Tighten with hex key"
ru["kitHex"] = "Затянуть шестигранником"
en["kitHammer"] = "Use hammer"
ru["kitHammer"] = "Взять молоток"
en["kitCheck"] = "Turn over and test stability"
ru["kitCheck"] = "Проверить устойчивость"
en["kitHandover"] = "Hand over stool"
ru["kitHandover"] = "Сдать табурет"
en["kitSocket"] = "Stool · leg %d of 4"
ru["kitSocket"] = "Табурет · ножка %d из 4"
en["kitPaid"] = "Stool delivered · +$%d"
ru["kitPaid"] = "Табурет сдан · +$%d"
en["kitInspected"] = "Stable · $%d · mistakes: %d"
ru["kitInspected"] = "Стоит ровно · $%d · ошибок: %d"
en["kitNeedLeg"] = "The leg needs a bolt hole"
ru["kitNeedLeg"] = "Нужна ножка с отверстием"
en["kitNeedHex"] = "This bolt takes a hex key"
ru["kitNeedHex"] = "Для болта нужен шестигранник"
en["kitRetry"] = "Payment unconfirmed · retry"
ru["kitRetry"] = "Оплата не подтверждена · повторить"
en["shelfAccept"] = "Take shelf order"
ru["shelfAccept"] = "Взять заказ на полку"
en["shelfOffer"] = "Shelf · $%d + $%d for a clean build"
ru["shelfOffer"] = "Полка · $%d и $%d без ошибок"
en["shelfPaid"] = "Shelf delivered · +$%d"
ru["shelfPaid"] = "Полка сдана · +$%d"
en["shelfTitle"] = "Desktop shelf kit"
ru["shelfTitle"] = "Настольная полка"
en["shelfPlan"] = "Unfold shelf diagram"
ru["shelfPlan"] = "Развернуть схему полки"
en["shelfLeft"] = "Pick the left support"
ru["shelfLeft"] = "Взять левую опору"
en["shelfRight"] = "Pick the right support"
ru["shelfRight"] = "Взять правую опору"
en["shelfPlank"] = "Pick the long shelf board"
ru["shelfPlank"] = "Взять длинную доску"
en["shelfSeat"] = "Align support with outline"
ru["shelfSeat"] = "Поставить опору по метке"
en["shelfSlide"] = "Fit board onto both supports"
ru["shelfSlide"] = "Уложить доску на опоры"
en["shelfTest"] = "Load-test with books"
ru["shelfTest"] = "Проверить нагрузку книгами"
en["shelfHandover"] = "Hand over shelf"
ru["shelfHandover"] = "Сдать полку"
en["shelfJoint"] = "Shelf · joint %d of 3"
ru["shelfJoint"] = "Полка · узел %d из 3"
en["shelfNeedPart"] = "Match the outline on the plan"
ru["shelfNeedPart"] = "Сверь деталь со схемой"
en["cabinetAccept"] = "Take cabinet order"
ru["cabinetAccept"] = "Взять заказ на тумбу"
en["cabinetOffer"] = "Cabinet · $%d + $%d for a clean build"
ru["cabinetOffer"] = "Тумба · $%d и $%d без ошибок"
en["cabinetTitle"] = "Single-drawer cabinet"
ru["cabinetTitle"] = "Тумба с ящиком"
en["cabinetPlan"] = "Unfold cabinet plan"
ru["cabinetPlan"] = "Развернуть схему тумбы"
en["cabinetSides"] = "Pick the side panels"
ru["cabinetSides"] = "Взять боковины"
en["cabinetCase"] = "Join the cabinet panels"
ru["cabinetCase"] = "Собрать корпус"
en["cabinetRails"] = "Pick matching runners"
ru["cabinetRails"] = "Взять парные направляющие"
en["cabinetReversed"] = "Use reversed runners"
ru["cabinetReversed"] = "Поставить направляющие наоборот"
en["cabinetRailHint"] = "Point the brass stops to the back"
ru["cabinetRailHint"] = "Разверни упоры к задней стенке"
en["cabinetAlign"] = "Line up the runner stops"
ru["cabinetAlign"] = "Совместить упоры"
en["cabinetTray"] = "Pick the drawer tray"
ru["cabinetTray"] = "Взять выдвижной ящик"
en["cabinetInsert"] = "Seat drawer on both runners"
ru["cabinetInsert"] = "Вставить ящик в пазы"
en["cabinetHandle"] = "Attach the brass pull"
ru["cabinetHandle"] = "Прикрепить ручку"
en["cabinetJoint"] = "Cabinet · assembly %d of 3"
ru["cabinetJoint"] = "Тумба · узел %d из 3"
en["cabinetOpen"] = "Pull drawer to its stops"
ru["cabinetOpen"] = "Выдвинуть ящик до упора"
en["cabinetClose"] = "Slide drawer shut"
ru["cabinetClose"] = "Задвинуть ящик до конца"
en["cabinetHandover"] = "Hand over cabinet"
ru["cabinetHandover"] = "Сдать тумбу"
en["cabinetPaid"] = "Cabinet delivered · +$%d"
ru["cabinetPaid"] = "Тумба сдана · +$%d"
en["cabinetInspected"] = "Drawer runs smoothly · $%d · mistakes: %d"
ru["cabinetInspected"] = "Ящик ходит плавно · $%d · ошибок: %d"
en["courierOwnAccept"] = "Deliver on my own ride"
ru["courierOwnAccept"] = "Доставить на своём транспорте"
en["courierToOwnRack"] = "Use your own rear rack · №%d"
ru["courierToOwnRack"] = "На свой багажник · №%d"
en["courierOwnMount"] = "Mount your own ride"
ru["courierOwnMount"] = "Сядь на свой транспорт"
en["personalRack"] = "Your rear rack"
ru["personalRack"] = "Твой багажник"
en["personalRide"] = "Your ride"
ru["personalRide"] = "Твой транспорт"
en["courierAccept"] = "Deliver on the post bike"
ru["courierAccept"] = "Доставить на почтовом велосипеде"
en["courierOffer"] = "Parcel to №%d · $%d"
ru["courierOffer"] = "Посылка до №%d · $%d"
en["courierCeramics"] = "Fragile ceramics"
ru["courierCeramics"] = "Хрупкая керамика"
en["courierSortedOffer"] = "Match label №%d · $%d"
ru["courierSortedOffer"] = "Сверить этикетку №%d · $%d"
en["courierSortedCeramicOffer"] = "Sort and pack ceramics · №%d · $%d"
ru["courierSortedCeramicOffer"] =
	"Сверить и упаковать керамику · №%d · $%d"
en["courierSortCeramics"] = "Match label and pack ceramics"
ru["courierSortCeramics"] = "Сверить этикетку и упаковать керамику"
en["courierCeramicOffer"] = "Ceramics to №%d · $%d"
ru["courierCeramicOffer"] = "Керамика до №%d · $%d"
en["offerScrapeFirst"] = "Scrape the wall, then cover the floor."
ru["offerScrapeFirst"] = "Зачисти стену и укрой пол."
en["offerCoverFloor"] = "Cover the floor before painting."
ru["offerCoverFloor"] = "Перед покраской укрой пол."
en["offersAvailable"] = "Available only"
ru["offersAvailable"] = "Только доступные"
en["offersAll"] = "All offers"
ru["offersAll"] = "Все заказы"
en["districtByWork"] = "Active first"
ru["districtByWork"] = "Сначала текущие"
en["districtResume"] = "Resume"
ru["districtResume"] = "Продолжить"
en["offerNextOrder"], ru["offerNextOrder"] = "Next order", "Следующий заказ"
en["offerAddress"], ru["offerAddress"] = "Address", "Адрес"
en["offerPostAddress"], ru["offerPostAddress"] =
	"POST → recipient №%d", "POST → получатель №%d"
en["offerMoveAddress"], ru["offerMoveAddress"] =
	"MOVE → recipient №%d", "MOVE → получатель №%d"
en["offerDeskAddress"], ru["offerDeskAddress"] = "Home desk", "Стол у себя дома"
en["offerExpectedPayout"], ru["offerExpectedPayout"] =
	"Expected payout", "Ожидаемая выплата"
en["offerKitRange"], ru["offerKitRange"] =
	"Base $%d · clean up to $%d", "Основа $%d · без ошибок до $%d"
en["offerFeaturedKit"], ru["offerFeaturedKit"] = "Featured", "Спецзаказ"
en["offerRentalNet"], ru["offerRentalNet"] =
	"With hire: $%d after $%d rental", "С арендой: $%d после вычета $%d"
en["offerOwnNet"], ru["offerOwnNet"] =
	"If your van is free: $%d", "Если свой фургон свободен: $%d"
en["offerOwnList"], ru["offerOwnList"] =
	"№%d · if own van free $%d · hire $%d",
	"№%d · свой свободен $%d · аренда $%d"
en["offerRequirements"], ru["offerRequirements"] = "Requirements", "Требования"
en["offerKitTools"], ru["offerKitTools"] =
	"Kit and tools at the desk", "Комплект и инструмент у стола"
en["offerKitSelect"], ru["offerKitSelect"] =
	"Choose a kit at the desk", "Выбрать комплект у стола"
en["offerBikeOption"], ru["offerBikeOption"] =
	"Service bike or free personal transport",
	"Служебный велосипед или свободный свой транспорт"
en["offerBikeProvided"], ru["offerBikeProvided"] =
	"Service bike at POST", "Служебный велосипед у POST"
en["offerSortRequirement"], ru["offerSortRequirement"] =
	"Match the delivery label", "Сверить адрес на этикетке"
en["offerFragileRequirement"], ru["offerFragileRequirement"] =
	"Pack fragile goods", "Упаковать хрупкий груз"
en["offerStrapsRequirement"], ru["offerStrapsRequirement"] =
	"Cabinet 4×3×2 · secure with straps", "Шкаф 4×3×2 · закрепить ремнями"
en["offerRentAtHandover"], ru["offerRentAtHandover"] =
	"Rental deducted at handover, not up front",
	"Аренда вычитается при сдаче, не заранее"
en["offerPlannedStages"], ru["offerPlannedStages"] = "Planned stages", "Этапы работы"
en["offerAcceptAtStation"], ru["offerAcceptAtStation"] =
	"Accept the order at the station", "Принять заказ на месте"
en["offerDetails"], ru["offerDetails"] = "Details", "Подробнее"
en["offerDetailsLoading"], ru["offerDetailsLoading"] =
	"Offer details are loading", "Уточняем условия заказа"
en["homePortalEnter"], ru["homePortalEnter"] = "Enter home", "Войти домой"
en["homePortalExit"], ru["homePortalExit"] = "Leave room", "Выйти из комнаты"
en["homePortalDoor"], ru["homePortalDoor"] = "Home entrance", "Вход в дом"
en["homePortalAtDoor"], ru["homePortalAtDoor"] = "At the door", "У двери"
en["ownWorkshopEnter"], ru["ownWorkshopEnter"] =
	"Enter workshop", "Войти в мастерскую"
en["ownWorkshopExit"], ru["ownWorkshopExit"] =
	"Leave workshop", "Выйти из мастерской"
en["ownWorkshopDoor"], ru["ownWorkshopDoor"] = "Workshop", "Мастерская"
en["ownWorkshopAtDoor"], ru["ownWorkshopAtDoor"] = "At the exit", "У выхода"
en["ownWorkshopExitLabel"], ru["ownWorkshopExitLabel"] = "Exit", "Выход"
en["ownWorkshopRouteWaiting"], ru["ownWorkshopRouteWaiting"] =
	"Exit not ready yet", "Выход пока недоступен"
en["ownWorkshopRouteExitFirst"], ru["ownWorkshopRouteExitFirst"] =
	"Leave workshop to continue", "Выйди из мастерской"
en["ownWorkshopExitHint"], ru["ownWorkshopExitHint"] =
	"Use the exit door", "Выйди через дверь"

en["offerRouteRetry"], ru["offerRouteRetry"] =
	"No route\nRetry", "Нет маршрута\nПовторить"
en["offerAssembleChoices"], ru["offerAssembleChoices"] =
	"Fasten 4 legs / 3 shelf joints / cabinet parts",
	"Закрепить 4 ножки / 3 узла полки / детали тумбы"
en["offerCheckChoices"], ru["offerCheckChoices"] =
	"Test stool, shelf or drawer both ways",
	"Проверить табурет, полку или открыть и закрыть ящик"
en["offerDoorAddress"], ru["offerDoorAddress"] =
	"Green door stand by home", "Зелёный дверной стенд у дома"
en["offerLampAddress"], ru["offerLampAddress"] =
	"Lamp test bench by home", "Стенд светильника у дома"
en["offerNookAddress"], ru["offerNookAddress"] =
	"Nina’s reading nook · KIT stand", "Уголок Нины · стойка KIT"
en["offerAtelierAddress"], ru["offerAtelierAddress"] =
	"Lev’s studio · ART stand", "Мастерская Льва · стойка ART"
en["offerDoorTools"], ru["offerDoorTools"] =
	"Fittings and tools at the stand", "Детали и инструмент на стенде"
en["offerDoorRepeat"], ru["offerDoorRepeat"] =
	"Repeat diagnosis, repair and both tests",
	"Повторить диагностику, ремонт и обе проверки"
en["offerLampPrerequisite"], ru["offerLampPrerequisite"] =
	"Requires one completed door repair",
	"Требуется один сданный ремонт двери"
en["offerLampTools"], ru["offerLampTools"] =
	"Module and diagnostic tools at the bench",
	"Модуль и инструмент диагностики на стенде"
en["offerNookMaterials"], ru["offerNookMaterials"] =
	"KIT materials, mint paint, shelf and light",
	"Материалы KIT, мятная краска, полка и подсветка"
en["offerAtelierMaterials"], ru["offerAtelierMaterials"] =
	"Cabinet kit and fragile ART supplies",
	"Комплект тумбы и хрупкие материалы ART"
en["offerWholeProject"], ru["offerWholeProject"] = "Whole project", "За весь проект"
en["offerProjectFinalPay"], ru["offerProjectFinalPay"] =
	"Payment only after final handover",
	"Выплата только после сдачи проекта"
en["offerNookSupplies"], ru["offerNookSupplies"] =
	"Collect KIT supplies and deliver to the nook",
	"Забрать материалы KIT и доставить в уголок"
en["offerNookPaint"], ru["offerNookPaint"] =
	"Prepare, paint mint wall and hand it over",
	"Подготовить, покрасить и сдать мятную стену"
en["offerNookShelfBuild"], ru["offerNookShelfBuild"] =
	"Build and check the shelf", "Собрать и проверить полку"
en["offerNookToneMount"], ru["offerNookToneMount"] =
	"Choose light tone and mount the shelf",
	"Выбрать оттенок подсветки и установить полку"
en["offerNookLightRepair"], ru["offerNookLightRepair"] =
	"Diagnose and repair the mounted light",
	"Диагностировать и починить подсветку"
en["offerAtelierBuild"], ru["offerAtelierBuild"] =
	"Unpack and assemble the cabinet", "Распаковать и собрать тумбу"
en["offerAtelierLayout"], ru["offerAtelierLayout"] =
	"Choose one of two cabinet layouts",
	"Выбрать одно из двух мест для тумбы"
en["offerAtelierDeliverStock"], ru["offerAtelierDeliverStock"] =
	"Carry supplies to the studio and stock cabinet",
	"Доставить материалы в мастерскую и разложить в тумбе"
en["districtMoveQuote"] = "№%d · $%d − $%d hire = $%d"
ru["districtMoveQuote"] = "№%d · $%d − $%d аренды = $%d"
en["districtOwnVanQuote"] = "Own van $%d · hire $%d"
ru["districtOwnVanQuote"] = "Свой фургон $%d · аренда $%d"
en["localMila"] = "Local request · Mila’s rose wall"
ru["localMila"] = "Заказ рядом · розовая стена Милы"
en["localMilaBrief"] = "Mila wants a dusty rose accent wall. Cover the floor, then paint it."
ru["localMilaBrief"] =
	"Мила хочет стену пыльно-розового цвета. Укрой пол и покрась стену."
en["localLev"] = "Local request · Lev’s light wall"
ru["localLev"] = "Заказ рядом · светлая стена Льва"
en["localLevBrief"] =
	"Lev wants a warm white background. Cover the floor, then paint the tall wall."
ru["localLevBrief"] =
	"Лев хочет тёплый белый фон. Укрой пол и покрась высокую стену."
en["localNina"] = "Local request · Nina’s mint wall"
ru["localNina"] = "Заказ рядом · мятная стена Нины"
en["localNinaBrief"] = "Nina wants a mint wall. Cover the floor, then paint the wide panel."
ru["localNinaBrief"] =
	"Нина хочет мятную стену. Укрой пол и покрась широкую панель."
en["offersByPay"] = "Pay ↓"
ru["offersByPay"] = "Оплата ↓"
en["offersByXP"] = "Required XP ↑"
ru["offersByXP"] = "Нужный опыт ↑"
en["courierPlanSortLift"], ru["courierPlanSortLift"] =
	"Match and pick up parcel", "Сверить и забрать посылку"
en["courierSort"] = "Match the parcel label to your order"
ru["courierSort"] = "Сверь этикетку с адресом заказа"
en["courierChooseBox"] = "Select this parcel"
ru["courierChooseBox"] = "Выбрать коробку"
en["courierMatchLabel"] = "Order №%d · Label №%d"
ru["courierMatchLabel"] = "Заказ №%d · Этикетка №%d"
en["courierWrongLabel"] = "Look for №%d · This box is №%d"
ru["courierWrongLabel"] = "Нужен №%d · На коробке №%d"
en["courierPack"] = "Pack the plates for the ride"
ru["courierPack"] = "Упаковать тарелки для поездки"
en["courierCeramicHint"] = "Three plates · choose protection"
ru["courierCeramicHint"] = "Три тарелки · выбери защиту"
en["courierRattle"] = "The plates rattle · add padding"
ru["courierRattle"] = "Тарелки гремят · нужны прокладки"
en["courierPaper"] = "Wrap in paper"
ru["courierPaper"] = "Завернуть в бумагу"
en["courierPad"] = "Fit foam dividers"
ru["courierPad"] = "Вставить мягкие прокладки"
en["courierPickup"] = "Pick up the parcel"
ru["courierPickup"] = "Взять посылку"
en["courierToRack"] = "Carry to the green bike · №%d"
ru["courierToRack"] = "К зелёному велосипеду · №%d"
en["courierStrap"] = "Strap parcel onto rack"
ru["courierStrap"] = "Закрепить на багажнике"
en["courierMount"] = "Mount delivery bike"
ru["courierMount"] = "Сесть на велосипед"
en["courierRideHint"] = "Ride to №%d · W/S + A/D"
ru["courierRideHint"] = "К адресу №%d · W/S и A/D"
en["courierRideTouchHint"] = "To №%d · use the touch stick"
ru["courierRideTouchHint"] = "К №%d · экранный джойстик"
en["courierRideNeutralHint"] = "Ride to №%d"
ru["courierRideNeutralHint"] = "Езжай к №%d"
en["courierUnload"] = "Unload parcel"
ru["courierUnload"] = "Снять посылку"
en["courierDock"] = "Park beside №%d to unload"
ru["courierDock"] = "Для выгрузки припаркуйся у №%d"
en["courierSubmit"] = "Hand parcel to recipient"
ru["courierSubmit"] = "Передать адресату"
en["doorAccept"] = "Take door repair"
ru["doorAccept"] = "Взять заказ на дверь"
en["districtRepairAbandon"] = "Abandon this repair"
ru["districtRepairAbandon"] = "Отказаться от ремонта"
en["districtRepairAbandonWarning"] = "Reset this repair. No pay or penalty."
ru["districtRepairAbandonWarning"] =
	"Ремонт начнётся заново. Без выплаты и штрафа."
en["districtRepairAbandonPending"] = "Waiting for the server to confirm the reset."
ru["districtRepairAbandonPending"] =
	"Ждём подтверждения сброса от сервера."
en["districtLampAbandon"] = "Abandon lamp repair"
ru["districtLampAbandon"] = "Отказаться от ремонта светильника"
en["districtLampAbandonWarning"] = "Reset the lamp repair. No pay or penalty."
ru["districtLampAbandonWarning"] =
	"Ремонт светильника сбросится. Без выплаты и штрафа."
en["districtLampAbandonPending"] = "Waiting for the server to confirm the reset."
ru["districtLampAbandonPending"] =
	"Ждём подтверждения отказа от сервера."
en["districtWorkshopAbandon"] = "Abandon assembly"
ru["districtWorkshopAbandon"] = "Отказаться от сборки"
en["districtWorkshopAbandonWarning"] = "Reset the current kit. No pay or penalty."
ru["districtWorkshopAbandonWarning"] =
	"Текущая сборка сбросится. Без выплаты и штрафа."
en["districtWorkshopAbandonPending"] = "Waiting for the server to confirm the reset."
ru["districtWorkshopAbandonPending"] =
	"Ждём подтверждения сброса от сервера."
en["districtCourierAbandon"] = "Abandon delivery"
ru["districtCourierAbandon"] = "Отказаться от доставки"
en["districtCourierAbandonWarning"] = "Return the parcel. No pay or penalty."
ru["districtCourierAbandonWarning"] =
	"Посылка вернётся в выдачу. Без выплаты и штрафа."
en["districtCourierAbandonPending"] = "Waiting for the server to confirm the reset."
ru["districtCourierAbandonPending"] =
	"Ждём подтверждения сброса от сервера."
en["districtMovingAbandon"] = "Abandon move"
ru["districtMovingAbandon"] = "Отказаться от переезда"
en["districtMovingAbandonWarning"] = "Return the furniture. No pay or rental charge."
ru["districtMovingAbandonWarning"] =
	"Груз вернётся в выдачу. Без выплаты и платы за аренду."
en["districtMovingAbandonPending"] = "Waiting for the server to confirm the reset."
ru["districtMovingAbandonPending"] =
	"Ждём подтверждения сброса от сервера."
en["assemblyPlanTitle"] = "Assembly plan · %s · %d/5"
ru["assemblyPlanTitle"] = "План сборки · %s · %d/5"
en["assemblyPlan-stool"], ru["assemblyPlan-stool"] = "Stool", "Табурет"
en["assemblyPlan-shelf"], ru["assemblyPlan-shelf"] = "Shelf", "Полка"
en["assemblyPlan-cabinet"], ru["assemblyPlan-cabinet"] = "Cabinet", "Тумба"
en["assemblyPlanUnpack"], ru["assemblyPlanUnpack"] =
	"Unpack kit", "Распаковать комплект"
en["assemblyPlanRead"], ru["assemblyPlanRead"] = "Read plan", "Открыть схему"
en["assemblyPlanBuild-stool"], ru["assemblyPlanBuild-stool"] =
	"Fasten legs: %d/%d", "Закрепить ножки: %d/%d"
en["assemblyPlanBuild-shelf"], ru["assemblyPlanBuild-shelf"] =
	"Fasten joints: %d/%d", "Закрепить узлы: %d/%d"
en["assemblyPlanBuild-cabinet"], ru["assemblyPlanBuild-cabinet"] =
	"Body, runners, drawer: %d/%d", "Корпус, направляющие, ящик: %d/%d"
en["assemblyPlanCheck-stool"], ru["assemblyPlanCheck-stool"] =
	"Check stability", "Проверить устойчивость"
en["assemblyPlanCheck-shelf"], ru["assemblyPlanCheck-shelf"] =
	"Check shelf", "Проверить полку"
en["assemblyPlanCheck-cabinet"], ru["assemblyPlanCheck-cabinet"] =
	"Open and close drawer", "Открыть и закрыть ящик"
en["assemblyPlanHandover"], ru["assemblyPlanHandover"] = "Hand over order", "Сдать заказ"
en["assemblyPlanQuote"], ru["assemblyPlanQuote"] =
	"Errors: %d · Current quote $%d", "Ошибок: %d · К выплате сейчас $%d"
en["doorRepairPlanTitle"], ru["doorRepairPlanTitle"] =
	"Door repair plan", "План ремонта двери"
en["lampRepairPlanTitle"], ru["lampRepairPlanTitle"] =
	"Lamp repair plan", "План ремонта светильника"
en["doorPlanInspect"], ru["doorPlanInspect"] = "Inspect door", "Осмотреть дверь"
en["doorPlanDiagnose"], ru["doorPlanDiagnose"] =
	"Find the fault", "Определить неисправность"
en["doorPlanPart"], ru["doorPlanPart"] = "Select a spare part", "Подобрать деталь"
en["doorPlanFasten"], ru["doorPlanFasten"] =
	"Align and fasten", "Совместить и закрепить"
en["doorPlanOpen"], ru["doorPlanOpen"] = "Test opening", "Проверить открывание"
en["doorPlanClose"], ru["doorPlanClose"] = "Test closing", "Проверить закрывание"
en["doorPlanSubmit"], ru["doorPlanSubmit"] = "Hand over order", "Сдать заказ"
en["lampPlanInspect"], ru["lampPlanInspect"] =
	"Run diagnostic", "Запустить диагностику"
en["lampPlanDiagnose"], ru["lampPlanDiagnose"] =
	"Identify fault from signal",
	"Определить неисправность по сигналу"
en["lampPlanReplace"], ru["lampPlanReplace"] =
	"Fit replacement module", "Установить сменный модуль"
en["lampPlanLow"], ru["lampPlanLow"] =
	"Test low brightness", "Проверить слабый свет"
en["lampPlanHigh"], ru["lampPlanHigh"] =
	"Test high brightness", "Проверить яркий свет"
en["lampPlanSubmit"], ru["lampPlanSubmit"] = "Hand over order", "Сдать заказ"
en["doorRepairPlanSummary"], ru["doorRepairPlanSummary"] =
	"Fault checks: %d/%d · Current quote $%d",
	"Проверено: %d/%d · К выплате сейчас $%d"
en["lampRepairPlanSummary"], ru["lampRepairPlanSummary"] =
	"Light tests: %d/%d · Current quote $%d",
	"Проверки света: %d/%d · К выплате сейчас $%d"
en["kitSelectTool"] = "Choose the tool from the plan"
ru["kitSelectTool"] = "Выбери инструмент по схеме"
en["kitSelectPart"] = "Match the part to the diagram"
ru["kitSelectPart"] = "Подбери деталь по чертежу"
en["doorFindFault"] = "Find the fitting that causes the fault"
ru["doorFindFault"] = "Определи неисправный узел"
en["doorSelectPart"] = "Choose the matching spare part"
ru["doorSelectPart"] = "Подбери запчасть для ремонта"
en["doorAlignMarks"] = "Line up the marks and fasten the fitting"
ru["doorAlignMarks"] = "Совмести метки и закрепи деталь"
en["doorInspect"] = "Try the faulty door"
ru["doorInspect"] = "Осмотреть и попробовать дверь"
en["doorHinge"] = "Inspect the upper hinge"
ru["doorHinge"] = "Проверить верхнюю петлю"
en["doorLatch"] = "Inspect the latch"
ru["doorLatch"] = "Проверить защёлку"
en["doorPin"] = "Fit a new hinge pin"
ru["doorPin"] = "Взять штифт для петли"
en["doorPlate"] = "Fit a new strike plate"
ru["doorPlate"] = "Взять ответную планку"
en["doorAdjust"] = "Shift by one notch"
ru["doorAdjust"] = "Сдвинуть на одно деление"
en["doorFasten"] = "Tighten the fitting"
ru["doorFasten"] = "Закрепить деталь"
en["doorOpen"] = "Test the swing"
ru["doorOpen"] = "Открыть до упора"
en["doorClose"] = "Test the catch"
ru["doorClose"] = "Закрыть до щелчка"
en["doorSubmit"] = "Hand over the door"
ru["doorSubmit"] = "Сдать дверь"
en["doorHintOffer"] = "Repair call · $%d"
ru["doorHintOffer"] = "Заказ на ремонт · $%d"
en["doorHintInspect"] = "Look at the gap around the frame"
ru["doorHintInspect"] = "Осмотри зазор между дверью и рамой"
en["doorDroops"] = "The far corner drags on the floor"
ru["doorDroops"] = "Дальний угол цепляет пол"
en["doorSticks"] = "Door stays ajar at the handle"
ru["doorSticks"] = "Дверь застревает со стороны ручки"
en["doorOtherCause"] = "That fitting moves freely. Try the other one."
ru["doorOtherCause"] = "Этот узел исправен. Проверь второй."
en["doorWornPin"] = "Upper hinge pin is worn"
ru["doorWornPin"] = "Верхняя петля люфтит"
en["doorBentPlate"] = "Strike plate is bent"
ru["doorBentPlate"] = "Ответная планка погнута"
en["doorOtherPart"] = "This part does not fit the fault"
ru["doorOtherPart"] = "Эта деталь здесь не подходит"
en["doorHintAlign"] = "Notch %d · align with mark %d"
ru["doorHintAlign"] = "Деление %d · метка на %d"
en["doorMiss"] = "Notch %d · move to mark %d first"
ru["doorMiss"] = "Деление %d · сдвинь к метке %d"
en["doorHintOpen"] = "Fitting secured · test the swing"
ru["doorHintOpen"] = "Деталь закреплена · проверь ход"
en["doorHintClose"] = "Fully open · check that it closes"
ru["doorHintClose"] = "Открылась полностью · проверь закрытие"
en["doorHintSubmit"] = "Door works · collect $%d"
ru["doorHintSubmit"] = "Дверь исправна · к оплате $%d"
en["doorNextOffer"] = "Earned $%d · next repair $%d"
ru["doorNextOffer"] = "Получено $%d · новый заказ $%d"
en["doorPairBrief"] = "Two faults · door stand"
ru["doorPairBrief"] = "Две неисправности · дверной стенд"
en["doorPrecisionBrief"] = "Precision fitting · four notches"
ru["doorPrecisionBrief"] = "Точная регулировка · четыре деления"
en["doorPrecisionOffer"] = "Precision fitting · $%d after testing"
ru["doorPrecisionOffer"] =
	"Точная регулировка · $%d после проверки хода"
en["assemblyCommissionOffer"] = "District commission · $%d + $%d for a clean build"
ru["assemblyCommissionOffer"] =
	"Заказ района · $%d и $%d за чистую сборку"
en["assemblyCommissionMax"] = "Up to $%d"
ru["assemblyCommissionMax"] = "До $%d"
en["assemblyCommission-stool"] = "Stool commission"
ru["assemblyCommission-stool"] = "Заказ на табурет"
en["assemblyCommission-shelf"] = "Shelf commission"
ru["assemblyCommission-shelf"] = "Заказ на полку"
en["assemblyCommission-cabinet"] = "Cabinet commission"
ru["assemblyCommission-cabinet"] = "Заказ на тумбу"
en["doorPairedOffer"] = "Two faults · $%d for the whole door"
ru["doorPairedOffer"] = "Две неисправности · $%d за дверь"
en["doorPairedInspect"] = "The door sags. Check the swing, then the catch."
ru["doorPairedInspect"] =
	"Дверь провисла. Проверь ход, затем защёлку."
en["doorStillSticks"] = "The door is level, but springs back at the handle."
ru["doorStillSticks"] =
	"Дверь ровная, но со стороны ручки отходит от рамы."
en["districtJobs"] = "Local jobs"
ru["districtJobs"] = "Работа в районе"
en["districtBack"] = "Back to Jobs"
ru["districtBack"] = "Назад к заказам"
en["districtDirections"] = "Show route"
ru["districtDirections"] = "Показать маршрут"
en["districtBusy"] = "No new order available"
ru["districtBusy"] = "Нет нового заказа"
en["districtCardWorkshop"] = "Furniture assembly · Home desk"
ru["districtCardWorkshop"] = "Сборка мебели · стол дома"
en["districtCardRenovation"] = "Client project · Reading nook"
ru["districtCardRenovation"] = "Проект клиента · Читальный уголок"
en["careerGoPainting"] = "Painting jobs"
ru["careerGoPainting"] = "Заказы на покраску"
en["careerGoWorkshop"] = "Route to workshop"
ru["careerGoWorkshop"] = "К верстаку"
en["careerGoRepair"] = "Door repairs"
ru["careerGoRepair"] = "К ремонту дверей"
en["careerGoLamp"] = "Lamp repairs"
ru["careerGoLamp"] = "К светильнику"
en["careerGoCourier"] = "Parcel deliveries"
ru["careerGoCourier"] = "К доставке посылок"
en["careerGoMoving"] = "Furniture moves"
ru["careerGoMoving"] = "К заказам на переезд"
en["careerFirstMoveRoute"] = "Try a move"
ru["careerFirstMoveRoute"] = "К переезду"
en["careerFirstCeramicsRoute"] = "Pack\nceramics"
ru["careerFirstCeramicsRoute"] = "К упаковке\nкерамики"
en["careerFirstNookRoute"] = "Nina’s\nreading nook"
ru["careerFirstNookRoute"] = "Уголок\nНины"
en["careerGoRenovation"] = "Route to Nina’s project"
ru["careerGoRenovation"] = "К проекту Нины"
en["careerSeeProject"] = "Review Nina’s project"
ru["careerSeeProject"] = "Посмотреть проект Нины"
en["careerTryMoving"] = "Next challenge · move a cabinet in the van"
ru["careerTryMoving"] =
	"Следующая цель · перевези шкаф на фургоне"
en["careerTitle"] = "Career"
ru["careerTitle"] = "Карьера"
en["districtReceipt"] = "Last payment · %s\n+$%d · +%d total XP"
ru["districtReceipt"] = "Последняя выплата · %s\n+$%d · +%d общего XP"
en["districtReceiptToast"] = "+$%d · +%d XP · View career"
ru["districtReceiptToast"] = "+$%d · +%d XP · Открыть карьеру"
en["districtReceiptFirstLampToast"] = "+$%d · +%d XP · Career\nNew: lamp diagnostics"
ru["districtReceiptFirstLampToast"] =
	"+$%d · +%d XP · Карьера\nНовое: диагностика лампы"
en["districtReceiptWorkshop"] = "Furniture assembly"
ru["districtReceiptWorkshop"] = "Сборка мебели"
en["districtReceiptRepair"] = "Door repair"
ru["districtReceiptRepair"] = "Ремонт двери"
en["districtReceiptLamp"] = "Lamp repair"
ru["districtReceiptLamp"] = "Ремонт светильника"
en["districtReceiptCourier"] = "Parcel delivery"
ru["districtReceiptCourier"] = "Доставка посылки"
en["districtReceiptMoving"] = "Furniture move"
ru["districtReceiptMoving"] = "Переезд"
en["careerLevel"] = "Level %d · %d total XP\n%d XP to next level · Reputation %d"
ru["careerLevel"] =
	"Уровень %d · %d общего опыта\nДо следующего уровня: %d · Репутация: %d"
en["careerPaint"] = "Painting · %d orders · %d painting XP"
ru["careerPaint"] =
	"Покраска · сдано заказов: %d · опыт покраски: %d"
en["careerAssembly"] = "Workshop · %d XP · pieces %d"
ru["careerAssembly"] = "Мастерская · %d XP · изделий %d"
en["careerRepair"] = "Repair · %d XP · doors %d"
ru["careerRepair"] = "Ремонт · %d XP · двери %d"
en["careerTransport"] = "Transport · %d XP · parcels %d · moves %d"
ru["careerTransport"] = "Перевозки · %d XP · посылки %d · переезды %d"
en["careerGarageAffordable"], ru["careerGarageAffordable"] =
	"Enough to buy", "Денег достаточно"
en["careerGarageNeed"], ru["careerGarageNeed"] = "Still need $%d", "Не хватает $%d"
en["careerGarageLocation"], ru["careerGarageLocation"] =
	"VAN sign beside MOVE", "Знак VAN рядом с MOVE"
en["careerGarageOwned"], ru["careerGarageOwned"] =
	"Personal van purchased", "Личный фургон приобретен"
en["careerGarageBenefit"], ru["careerGarageBenefit"] =
	"Use it for suitable loads, without rental",
	"Для подходящих грузов аренда не нужна"
en["careerNookDone"] = "Nina’s reading nook · signed off"
ru["careerNookDone"] = "Читальный уголок Нины · проект сдан"
en["careerNookOpen"] = "Nina’s reading nook · awaiting handover"
ru["careerNookOpen"] = "Читальный уголок Нины · ещё не сдан"
en["careerFinishEarned"] =
	"Level 2 reward · Indigo plaster. Choose it in Room plan at home after training."
ru["careerFinishEarned"] =
	"Награда за уровень 2 · индиговая штукатурка. После обучения её можно выбрать дома в плане комнаты."
en["careerFinishGoal"] = "Reach level 2 to unlock indigo plaster for your own walls."
ru["careerFinishGoal"] =
	"Достигни уровня 2, чтобы открыть индиговую штукатурку для своих стен."
en["wallIndigo"] = "Indigo plaster"
ru["wallIndigo"] = "Индиговая штукатурка"
en["finishUnlockLevel"] = "Reach career level 2"
ru["finishUnlockLevel"] = "Достигни уровня карьеры 2"
en["roomFinishes"] = "Wall and floor finishes"
ru["roomFinishes"] = "Отделка стен и пола"
en["finishWalls"] = "Walls"
ru["finishWalls"] = "Стены"
en["finishFloor"] = "Floor"
ru["finishFloor"] = "Пол"
en["finishChoose"] = "Choose a free sample to apply it to your room."
ru["finishChoose"] =
	"Выбери бесплатный образец, чтобы применить его в комнате."
en["finishSelected"] = "Applied"
ru["finishSelected"] = "Выбрано"
en["finishUnlockNina"] = "Finish Nina’s reading nook"
ru["finishUnlockNina"] = "Сдай Нине читальный уголок"
en["finishUnlockShelf"] = "Complete a shelf order at the workshop"
ru["finishUnlockShelf"] = "Сдай заказ на полку в мастерской"
en["wallLinen"] = "Warm linen"
ru["wallLinen"] = "Тёплый лён"
en["wallClay"] = "Terracotta plaster"
ru["wallClay"] = "Терракотовая штукатурка"
en["wallNina"] = "Nina’s mint"
ru["wallNina"] = "Мятный цвет Нины"
en["floorOak"] = "Oak boards"
ru["floorOak"] = "Дубовая доска"
en["floorSlate"] = "Grey slate"
ru["floorSlate"] = "Серый сланец"
en["floorBirch"] = "Light birch"
ru["floorBirch"] = "Светлая берёза"
en["homeErrorFinishLocked"] = "Complete the order shown on the sample first."
ru["homeErrorFinishLocked"] =
	"Сначала выполни заказ, указанный рядом с образцом."
en["nookProject"] = "Room renovation"
ru["nookProject"] = "Ремонт комнаты"
en["nookPlanDeliver"] = "Deliver supplies"
ru["nookPlanDeliver"] = "Доставить материалы"
en["nookPlanPaint"] = "Paint and hand over the wall"
ru["nookPlanPaint"] = "Покрасить и сдать стену"
en["nookPlanFurnish"] = "Furnish the reading nook"
ru["nookPlanFurnish"] = "Обустроить уголок"
en["nookPlanShelf"] = "Build, test and mount the shelf"
ru["nookPlanShelf"] = "Сборка, проверка и монтаж полки"
en["nookPlanLight"] = "Test the reading light"
ru["nookPlanLight"] = "Проверить подсветку"
en["nookRoom"] = "Client’s reading nook"
ru["nookRoom"] = "Читальный уголок клиента"
en["nookDepot"] = "KIT supply counter"
ru["nookDepot"] = "Склад у стойки KIT"
en["nookAccept"] = "Take the reading nook project"
ru["nookAccept"] = "Взять проект уголка"
en["nookBrief"] = "KIT supplies · $%d + %d XP for the whole nook"
ru["nookBrief"] = "Материалы из KIT · $%d и %d опыта за весь уголок"
en["nookLift"] = "Pick up the supply box"
ru["nookLift"] = "Поднять комплект"
en["nookKit"] = "Paint and fittings · carry to client"
ru["nookKit"] = "Краска и крепёж · отнеси клиенту"
en["nookDeliver"] = "Place supplies on the mat"
ru["nookDeliver"] = "Поставить комплект на коврик"
en["nookDestination"] = "Reading nook · materials delivery"
ru["nookDestination"] = "Читальный уголок · приём материалов"
en["nookStartPaint"] = "Open the mint paint"
ru["nookStartPaint"] = "Открыть мятную краску"
en["nookWelcome"] =
	"The books will go against this wall. Protect the floor, then roll on the mint paint you brought."
ru["nookWelcome"] =
	"У этой стены будут стоять книги. Защити пол и покрась стену валиком. Мятную краску ты уже принёс."
en["nookPayment"] = "Payment at the end of the whole project"
ru["nookPayment"] = "Оплата за весь проект после его сдачи"
en["nookReview"] =
	"Let me see how the mint turned out. I’ll sign off on the wall today and pay when the whole nook is ready."
ru["nookReview"] =
	"Покажи, как лёг мятный цвет. Сегодня приму стену, а рассчитаемся за весь уголок, когда он будет готов."
en["nookBusy"] = "Finish or cancel your current paint job"
ru["nookBusy"] = "Сдай или отмени текущую покраску"
en["nookPainting"] = "Continue painting the nook wall"
ru["nookPainting"] = "Продолжить покраску уголка"
en["nookSubmit"] = "Hand over Nina’s reading nook"
ru["nookSubmit"] = "Сдать Нине читальный уголок"
en["nookReviewResult"] = "View the finished project"
ru["nookReviewResult"] = "Посмотреть результат"
en["nookPrice"] = "Whole project · $%d + %d XP"
ru["nookPrice"] = "Весь проект · $%d и %d опыта"
en["nookResultTitle"] = "Nina’s reading nook"
ru["nookResultTitle"] = "Читальный уголок Нины"
en["nookResultPay"] = "Project accepted · +$%d · +%d XP"
ru["nookResultPay"] = "Проект принят · +$%d · +%d опыта"
en["nookShelfKit"] = "Nina’s reading nook · bookshelf"
ru["nookShelfKit"] = "Уголок Нины · книжная полка"
en["nookKeepWarm"] = "Choose warm light"
ru["nookKeepWarm"] = "Выбрать тёплый свет"
en["nookKeepCool"] = "Choose cool light"
ru["nookKeepCool"] = "Выбрать холодный свет"
en["nookSwitchLight"] = "Try the other light"
ru["nookSwitchLight"] = "Сменить оттенок"
en["nookTryLight"] = "Compare lighting for the reading shelf"
ru["nookTryLight"] = "Сравни освещение полки для чтения"
en["nookMountShelf"] = "Mount the shelf on the mint wall"
ru["nookMountShelf"] = "Закрепить полку на мятной стене"
en["nookShelfInstalled"] = "Bookshelf installed"
ru["nookShelfInstalled"] = "Книжная полка установлена"
en["nookConfirmLight"] = "Confirm the reading light"
ru["nookConfirmLight"] = "Подтвердить работу подсветки"
en["nookLightPassed"] = "Both settings work · then return to the drawing"
ru["nookLightPassed"] = "Оба режима работают · дальше к чертежу"
en["districtCardAtelier"] = "Client project · Lev’s studio"
ru["districtCardAtelier"] = "Проект клиента · Мастерская Льва"
en["careerGoAtelier"] = "Go to Lev’s studio"
ru["careerGoAtelier"] = "В мастерскую Льва"
en["careerSeeAtelier"] = "View Lev’s studio"
ru["careerSeeAtelier"] = "Сравнение мастерской"
en["atelierProject"] = "Studio upgrade"
ru["atelierProject"] = "Обустройство мастерской"
en["atelierPlanCabinet"] = "Build, test and place the cabinet"
ru["atelierPlanCabinet"] = "Сборка, проверка и установка тумбы"
en["atelierPlanSupplies"] = "Pack and stock supplies"
ru["atelierPlanSupplies"] = "Упаковать и разложить материалы"
en["atelierRoom"] = "Lev’s studio"
ru["atelierRoom"] = "Мастерская Льва"
en["atelierDepot"] = "ART supply stand"
ru["atelierDepot"] = "Стойка материалов ART"
en["atelierAccept"] = "Take the studio project"
ru["atelierAccept"] = "Взять проект мастерской"
en["atelierBrief"] = "Cabinet and supplies · $%d + %d XP at handover"
ru["atelierBrief"] = "Тумба и материалы · $%d и %d опыта за сдачу"
en["atelierCabinet"] = "Lev’s art cabinet"
ru["atelierCabinet"] = "Тумба для материалов Льва"
en["atelierLayoutHint"] = "Compare both layouts and confirm the one you like"
ru["atelierLayoutHint"] =
	"Сравни обе расстановки и подтверди выбранную"
en["atelierFitEasel"] = "Install by the easel"
ru["atelierFitEasel"] = "Поставить у мольберта"
en["atelierFitSupplies"] = "Install at the supply wall"
ru["atelierFitSupplies"] = "Поставить у стены для запасов"
en["atelierSwitchLayout"] = "Try the other layout"
ru["atelierSwitchLayout"] = "Посмотреть другую расстановку"
en["atelierPack"] = "Protect the ceramic palettes"
ru["atelierPack"] = "Упаковать керамические палитры"
en["atelierFragile"] = "Art supplies · fragile"
ru["atelierFragile"] = "Материалы · хрупкий груз"
en["atelierLift"] = "Lift the packed supplies"
ru["atelierLift"] = "Поднять упакованный комплект"
en["atelierStock"] = "Stock the cabinet"
ru["atelierStock"] = "Разложить материалы на тумбе"
en["atelierSubmit"] = "Hand over the studio"
ru["atelierSubmit"] = "Сдать мастерскую Льву"
en["atelierReview"] = "View the finished studio"
ru["atelierReview"] = "Посмотреть готовую мастерскую"
en["atelierDoneEasel"] = "Drawer tested · supplies by the easel"
ru["atelierDoneEasel"] = "Ящик проверен · материалы у мольберта"
en["atelierDoneSupplies"] = "Drawer tested · supply wall stocked"
ru["atelierDoneSupplies"] =
	"Ящик проверен · материалы у стены для запасов"
en["districtCardCourier"] = "Parcel delivery · POST counter"
ru["districtCardCourier"] = "Доставка посылки · стойка POST"
en["districtCardRepair"] = "Door repair · Green frame by home"
ru["districtCardRepair"] = "Ремонт двери · зелёная рама у дома"
en["districtCourier"] = "POST counter"
ru["districtCourier"] = "Стойка POST"
en["careerRepairAndLamp"] = "Repair · %d XP · doors %d · lights %d"
ru["careerRepairAndLamp"] = "Ремонт · %d XP · двери %d · светильники %d"
en["districtLamp"] = "Lamp bench"
ru["districtLamp"] = "Стенд светильника"
en["districtCardLamp"] = "Repair a lamp · test bench"
ru["districtCardLamp"] = "Ремонт светильника · стенд"
en["lampUnlock"] = "Finish and hand over one door repair"
ru["lampUnlock"] = "Сдай один заказ на ремонт двери"
en["lampAccept"] = "Take lamp repair"
ru["lampAccept"] = "Взять ремонт светильника"
en["lampInspect"] = "Run the diagnostic"
ru["lampInspect"] = "Запустить диагностику"
en["lampDiagnose"] = "Inspect the signal"
ru["lampDiagnose"] = "Проверь сигнал"
en["lampReplace"] = "Choose a replacement module"
ru["lampReplace"] = "Выбери сменный модуль"
en["lampTraceEmitter"] = "Check the light module"
ru["lampTraceEmitter"] = "Проверить световой модуль"
en["lampTraceControl"] = "Check the control module"
ru["lampTraceControl"] = "Проверить модуль управления"
en["lampFitEmitter"] = "Fit the light module"
ru["lampFitEmitter"] = "Установить световой модуль"
en["lampFitControl"] = "Fit the control module"
ru["lampFitControl"] = "Установить модуль управления"
en["lampLow"] = "Test low brightness"
ru["lampLow"] = "Проверить слабый свет"
en["lampHigh"] = "Test high brightness"
ru["lampHigh"] = "Проверить яркий свет"
en["lampSubmit"] = "Hand over the lamp"
ru["lampSubmit"] = "Сдать светильник"
en["lampHintOffer"] = "Repair the lamp · $%d"
ru["lampHintOffer"] = "Ремонт светильника · $%d"
en["lampHintInspect"] = "Run the test and read the indicator"
ru["lampHintInspect"] = "Запусти тест и посмотри на индикатор"
en["lampAmber"] = "Amber signal · light module"
ru["lampAmber"] = "Янтарный сигнал · световой модуль"
en["lampBlue"] = "Blue signal · control module"
ru["lampBlue"] = "Синий сигнал · модуль управления"
en["lampWrongSignal"] = "Read the indicator again"
ru["lampWrongSignal"] = "Посмотри на сигнал ещё раз"
en["lampWrongPart"] = "Choose the module from the diagnosis"
ru["lampWrongPart"] =
	"Поставь модуль, указанный при диагностике"
en["lampWrongSignalAmber"] = "Wrong check · light module"
ru["lampWrongSignalAmber"] = "Не та проверка · световой модуль"
en["lampWrongSignalBlue"] = "Wrong check · control module"
ru["lampWrongSignalBlue"] = "Не та проверка · модуль управления"
en["lampWrongPartAmber"] = "Wrong part · light module"
ru["lampWrongPartAmber"] = "Не та деталь · световой модуль"
en["lampWrongPartBlue"] = "Wrong part · control module"
ru["lampWrongPartBlue"] = "Не та деталь · модуль управления"
en["lampHintLow"] = "Module fitted · start with low brightness"
ru["lampHintLow"] = "Модуль установлен · начни со слабого света"
en["lampHintHigh"] = "Low brightness passed · test high"
ru["lampHintHigh"] = "Слабый свет работает · проверь яркий"
en["lampHintSubmit"] = "Both tests passed · $%d at handover"
ru["lampHintSubmit"] = "Оба теста пройдены · $%d при сдаче"
en["lampHintPaid"] = "Repair complete · next order $%d"
ru["lampHintPaid"] = "Ремонт сдан · следующий заказ $%d"
en["districtRepair"] = "Repair door"
ru["districtRepair"] = "Ремонтная дверь"
en["districtPrompt"] = "Hold the button at the worksite"
ru["districtPrompt"] = "Удерживай кнопку у объекта"
en["districtWalk"] = "Follow the arrow to the worksite"
ru["districtWalk"] = "Иди по стрелке к месту работы"
en["cargoRack"] = "Rear rack"
ru["cargoRack"] = "Багажник"
en["cargoBike"] = "Delivery bike"
ru["cargoBike"] = "Велосипед"
en["parcelRecipient"] = "Recipient"
ru["parcelRecipient"] = "Получатель"
en["courierPedal"] = "Ride to the numbered post"
ru["courierPedal"] = "Езжай к стойке с номером"
en["pickBike"] = "Choose bicycle"
ru["pickBike"] = "Выбрать велосипед"
en["pickScooter"] = "Choose e-scooter"
ru["pickScooter"] = "Выбрать электросамокат"
en["starterGift"] = "Free first ride · collect by the road at P"
ru["starterGift"] =
	"Первый транспорт бесплатно · забери у знака P на дороге"
en["mountBike"] = "Ride your bicycle"
ru["mountBike"] = "Сесть на свой велосипед"
en["mountScooter"] = "Ride your e-scooter"
ru["mountScooter"] = "Сесть на свой самокат"
en["starterDrive"] = "W/S to ride · A/D to steer · Space to get off"
ru["starterDrive"] = "W/S — ход · A/D — поворот · пробел — слезть"
en["moveAccept"] = "Take cabinet move · 4×3×2"
ru["moveAccept"] = "Взять переезд · шкаф 4×3×2"
en["moveOffer"] = "№%d · net $%d ($%d less $%d hire)"
ru["moveOffer"] = "№%d · итого $%d ($%d минус $%d аренды)"
en["moveWardrobe"] = "Tall wardrobe"
ru["moveWardrobe"] = "Высокий шкаф"
en["moveStrapsOrder"] = "Cabinet with tie-downs"
ru["moveStrapsOrder"] = "Шкаф с креплением ремнями"
en["moveStrapsAccept"] = "Take the tie-down delivery"
ru["moveStrapsAccept"] = "Взять заказ с креплением ремнями"
en["moveSecure"] = "Tighten both tie-downs"
ru["moveSecure"] = "Натянуть оба ремня"
en["moveStrapsHint"] = "Cargo bay · attach the straps before driving"
ru["moveStrapsHint"] =
	"Кузов · закрепи груз ремнями перед поездкой"
en["moveTallAccept"] = "Move wardrobe · 3×4×2"
ru["moveTallAccept"] = "Взять высокий шкаф · 3×4×2"
en["moveTallSize"] = "Wardrobe 3×4×2 · bay height 3.6"
ru["moveTallSize"] = "Шкаф 3×4×2 · высота кузова 3,6"
en["moveTilt"] = "Turn cabinet onto its side"
ru["moveTilt"] = "Повернуть шкаф на бок"
en["moveRoofBlocked"] = "Too tall · turn it on its side"
ru["moveRoofBlocked"] = "Упирается в крышу · поверни на бок"
en["moveBike"] = "Try bicycle rack"
ru["moveBike"] = "Примерить багажник велосипеда"
en["moveRent"] = "Hire cargo van"
ru["moveRent"] = "Арендовать фургон"
en["moveOwnVan"], ru["moveOwnVan"] = "Use your van", "Взять свой фургон"
en["moveOwnOffer"], ru["moveOwnOffer"] =
	"№%d · full payout $%d", "№%d · полная выплата $%d"
en["moveRentalStraps"], ru["moveRentalStraps"] =
	"№%d · tie-downs required · net $%d", "№%d · нужны ремни · на руки $%d"
en["moveOwnTallSize"], ru["moveOwnTallSize"] =
	"Wardrobe 3×4×2 · bay height 3.25", "Шкаф 3×4×2 · высота кузова 3,25"
en["garageBuy"], ru["garageBuy"] =
	"Buy compact van", "Купить компактный фургон"
en["garagePrice"], ru["garagePrice"] =
	"Compact van · $%d", "Компактный фургон · $%d"
en["garageOwn"], ru["garageOwn"] =
	"Your van · W/S to drive · A/D to steer",
	"Твой фургон · W/S — ход · A/D — поворот"
en["garageDrive"], ru["garageDrive"] = "Drive your van", "Сесть за руль фургона"
en["garageRecall"], ru["garageRecall"] =
	"Return van to parking", "Вернуть фургон на парковку"
en["garageWash"], ru["garageWash"] = "Wash your van", "Помыть фургон"
en["garageWashCaption"], ru["garageWashCaption"] =
	"Empty parked van · free",
	"Пустой фургон на парковке · бесплатно"
en["moveDimensions"] = "Cabinet 4×3×2 studs · choose a vehicle"
ru["moveDimensions"] = "Шкаф 4×3×2 · выбери транспорт"
en["moveTooBig"] = "Cabinet exceeds rack · choose van"
ru["moveTooBig"] = "Шкаф шире багажника · нужен фургон"
en["moveTerms"] = "№%d · take home $%d ($%d less $%d hire)"
ru["moveTerms"] = "№%d · на руки $%d ($%d минус $%d аренды)"
en["moveSelect"] = "Choose a vehicle for the cabinet"
ru["moveSelect"] = "Выбери транспорт для шкафа"
en["movePickup"] = "Lift the cabinet"
ru["movePickup"] = "Поднять шкаф"
en["moveLoad"] = "Secure cabinet in cargo bay"
ru["moveLoad"] = "Закрепить шкаф в отсеке"
en["moveBayHint"] = "Place cabinet in rear bay"
ru["moveBayHint"] = "Установи шкаф в задний отсек"
en["moveDrive"] = "Take driver's seat"
ru["moveDrive"] = "Сесть за руль"
en["moveRoad"] = "Drive to №%d · W/S + A/D"
ru["moveRoad"] = "Езжай к №%d · W/S и A/D"
en["moveRide"] = "Drive to the unloading bay"
ru["moveRide"] = "Езжай к месту разгрузки"
en["moveUnload"] = "Unload cabinet"
ru["moveUnload"] = "Выгрузить шкаф"
en["moveSubmit"] = "Hand over cabinet"
ru["moveSubmit"] = "Передать шкаф"
en["districtMoving"] = "MOVE counter"
ru["districtMoving"] = "Стойка MOVE"
en["districtCardMoving"] = "Furniture move · MOVE counter"
ru["districtCardMoving"] = "Переезд · стойка MOVE"
en["moveVan"] = "Hired van"
ru["moveVan"] = "Арендованный фургон"
en["moveBay"] = "Cargo bay"
ru["moveBay"] = "Грузовой отсек"
en["oak-divider-v1"] = "Oak passage divider"
ru["oak-divider-v1"] = "Дубовая перегородка с проходом"
en["oak-divider-v1Description"] =
	"Separate your desk or bed. Fit the included sliding door at the narrow post."
ru["oak-divider-v1Description"] =
	"Отдели стол или кровать. У узкой стойки можно установить комплектную дверь."
en["chooseConstructionBay"] =
	"Click the left or right half of the room. Rotate to move the doorway."
ru["chooseConstructionBay"] =
	"Выбери левую или правую половину комнаты. Поворот меняет сторону проёма."
en["homeErrorConstructionBay"] = "Choose a marked construction bay"
ru["homeErrorConstructionBay"] =
	"Выбери отмеченную строительную зону"
en["buildBays"] = "Two bays"
ru["buildBays"] = "Две зоны"
en["fitDividerDoor"] = "Fit sliding door"
ru["fitDividerDoor"] = "Установить раздвижную дверь"
en["removeDividerDoor"] = "Remove sliding door"
ru["removeDividerDoor"] = "Снять дверь"
en["openDividerDoor"] = "Slide open"
ru["openDividerDoor"] = "Открыть дверь"
en["closeDividerDoor"] = "Slide closed"
ru["closeDividerDoor"] = "Закрыть дверь"
en["dividerOccupied"] = "Doorway occupied · step clear"
ru["dividerOccupied"] = "Проём занят · отойди в сторону"
en["workwearBuy"], ru["workwearBuy"] = "Buy apron", "Купить фартук"
en["workwearWear"], ru["workwearWear"] = "Put on apron", "Надеть фартук"
en["workwearRemove"], ru["workwearRemove"] = "Take off apron", "Снять фартук"
en["workwearPrice"], ru["workwearPrice"] = "Work apron · $%d", "Рабочий фартук · $%d"
en["workwearNeed"], ru["workwearNeed"] = "Need $%d more", "Не хватает $%d"
en["workwearLocker"], ru["workwearLocker"] = "Your workwear", "Твоя рабочая форма"
function Strings.text(language: string, key: string): string
	return (if language == "ru" then ru[key] else en[key]) or en[key] or key
end
en["finishOriginal"], ru["finishOriginal"] = "Original", "Классика"
en["finishCoral"], ru["finishCoral"] = "Coral", "Коралл"
en["finishLagoon"], ru["finishLagoon"] = "Lagoon", "Лагуна"
function Strings.furnitureName(language: string, catalogId: string): string
	local variant = Finishes.variants[catalogId]
	if variant then
		return Strings.text(language, variant.baseId)
			.. " · "
			.. Strings.text(language, "finish" .. variant.accent)
	end
	return Strings.text(language, catalogId)
end
return table.freeze(Strings)
