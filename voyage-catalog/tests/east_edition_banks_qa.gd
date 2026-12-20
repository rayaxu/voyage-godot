extends "res://tests/campaign_banks_qa.gd"
## Read captures made during the 17/16 chapter campaigns. Check the new
## milestone, choice and ending independently, then use the base class for
## the whole manual save including the original departure snapshot.
func expected_save(saved:Dictionary,game)->Dictionary:
	var result:=saved.duplicate(true)
	var old:Dictionary=saved.east
	var n:=int(old.step)
	var ming:bool=saved.captain_id=="ming"
	check(not old.has("edition") and n>=1,"expected pre-edition capture")
	check(game.has_reached_ending()==(n==(17 if ming else 16)),"ending changed")
	var leg:=int(old.get("turnabout",{}).get("leg",0))
	var dest:=0
	var part:=false
	if ming:
		if n<=2:dest=n
		elif n<=7:
			dest=1+int(n/2.0)
			part=n==7
		elif n<=11:dest=n-3
		elif n<17:dest=10 if old.get("armada",false) else 9
		else:dest=13
	else:
		if n<10:
			dest=mini(7,n) if n<9 else 8
			part=n==8
		elif n==10:dest=11 if leg==6 else (10 if leg>=4 else 9)
		else:dest=14 if n==16 else 12
	var answers:=""
	for k in dest:
		var a:="0"
		if ming:
			if k==1:a=old.choices[1]
			if k==8:a=old.choices[11]
			if k==12:a=old.choices[15]
		else:
			if k<3:a=old.choices[k]
			if k==9 and leg>=4:a=str(int(old.turnabout.partner))
			if k==11:a=old.choices[10]
		answers+=a
	var bonds:=""
	for i in old.bonds.length():
		var keep:bool=(i<4 or (n==17 and i>=5)) if ming else (i==0 or (n==16 and i!=3))
		if keep:bonds+=old.bonds[i]
	var story:={"step":dest,"edition":2,"choices":answers,"bonds":bonds,
		"deferred":false,"sign_pending":false,"meetings":old.meetings}
	if part:story.first_choice=0
	if ming and dest>=10:story.armada=true
	if old.has("field") and (ming or n==16):story.field=old.field
	if old.get("pursuits",0)!=0:story.pursuits=old.pursuits
	result.east=JSON.parse_string(JSON.stringify(story))
	print("BOOK_MIGRATION ",label," ",n," -> ",dest," part ",part," complete ",game.has_reached_ending())
	return _with_oath_fields(result,game)
