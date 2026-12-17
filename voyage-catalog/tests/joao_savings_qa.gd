extends "res://tests/joao_continuous_qa.gd"
## A second ordinary campaign route. Deposit collection fees at the bank
## during the Venice guild jobs, then shop at night on the story route.
## Do not change encounters, combat draws, market prices or save data.
var principal:=0
var receipts:=0

func transfer(amount:int)->bool:
	if amount==0:return true
	if not g.at_bank() and not await enter(8):return false
	var wallet:int=g.balance
	var savings:int=g.bank_account
	if not g.bank_transaction("deposit" if amount>0 else "withdraw",absi(amount)):
		return fail("bank "+str([amount,savings,wallet]))
	if g.balance!=wallet-amount or g.bank_account!=savings+amount:return fail("bank balance drift")
	if amount>0:principal+=amount
	else:receipts-=amount
	note("BANK "+str([amount,g.bank_account,principal,receipts]))
	return true

func one_job()->bool:
	if not await super.one_job():return false
	if jobs%20==0 and g.balance>62000:
		if not await transfer(g.balance-45000):return false
	return true

func bordeaux()->bool:
	# Keep enough cash to finance the first sea crossing after Copenhagen.
	var release:=mini(g.bank_account,maxi(0,590000-g.balance))
	if not await transfer(-release):return false
	if not checkpoint("venice_bank"):return false
	return await super.bordeaux()

func purchase(item:int)->bool:
	if item!=19 or g.balance<560000:return await super.purchase(item)
	if not await sleep_to(2):return false
	var cash=g.balance
	if not await super.purchase(78):return false
	note("NIGHT_MARKET "+str([g.equipped_armor,cash-g.balance]))
	return checkpoint("copenhagen")

func sakai()->bool:
	if g.bank_account>0:
		if not await enter(8):return false
		if not await transfer(-g.bank_account):return false
	if receipts<=principal or g.bank_account!=0:return fail("interest")
	note("INTEREST "+str(receipts-principal))
	if not checkpoint("withdrawal"):return false
	return await super.sakai()

func south()->bool:
	if g.balance>=590000:
		if not await sleep_to(2):return false
		var cash=g.balance
		if not await purchase(73):return false
		note("NIGHT_MARKET "+str([g.equipped_weapon,cash-g.balance]))
		if not checkpoint("night_market"):return false
	return await super.south()
