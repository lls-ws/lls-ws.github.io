#!/bin/bash
set -e

WORK_DIR="simple-iptv-edit"
FILE_LLS="SimpleIPTV-LLS.zip"
SITE_HOST="https://github.io"
M3U_URL="${SITE_HOST}/iptv/LLS_TV.m3u"

cat << 'EOF' >> "${WORK_DIR}/components/MainScene/MainScene.brs"

function getChannelEpgNowNext(chId as string) as object
	if chId = "" or not m.epgMap.DoesExist(chId) then return invalid
	progs = m.epgMap[chId]
	if progs = invalid or type(progs) <> "roArray" then return invalid

	dtNow = CreateObject("roDateTime")
	nowSec = dtNow.AsSeconds()
	res = { nowTitle: "", nowTime: "", nowDesc: "", nextTitle: "", nextTime: "", nextDesc: "" }

	for each p in progs
		if p.startSec <= nowSec and p.stopSec > nowSec
			res.nowTitle = p.title
			res.nowTime = p.timeStr
			res.nowDesc = p.desc
		else if p.startSec > nowSec and res.nextTitle = ""
			res.nextTitle = p.title
			res.nextTime = p.timeStr
			res.nextDesc = p.desc
		end if
	end for
	return res
end function

sub showEpgForNode(chNode as object)
	if chNode = invalid then return
	updateClock()
	m.lblChannel.text = chNode.title
	info = getChannelEpgNowNext(chNode.id)

	if info <> invalid and (info.nowTitle <> "" or info.nextTitle <> "")
		if info.nowTitle <> ""
			m.lblNow.text = "AGORA (" + info.nowTime + "): " + info.nowTitle
			m.lblDescTitle.text = info.nowTitle + " (" + info.nowTime + ")"
		else
			m.lblNow.text = "AGORA: Programação não informada"
			m.lblDescTitle.text = chNode.title
		end if
		m.lblNext.text = ""
		if info.nextTitle <> "" then m.lblNext.text = "A SEGUIR (" + info.nextTime + "): " + info.nextTitle

		nowDescTxt = "Sem sinopse disponível para o programa atual."
		if info.nowDesc <> invalid and info.nowDesc <> "" then nowDescTxt = info.nowDesc
		nextHeaderTxt = ""
		nextDescTxt = ""
		if info.nextTitle <> ""
			nextHeaderTxt = "A SEGUIR (" + info.nextTime + "): " + info.nextTitle
			if info.nextDesc <> invalid and info.nextDesc <> "" then nextDescTxt = info.nextDesc
		end if
		renderColoredDesc(nowDescTxt, nextHeaderTxt, nextDescTxt)
	else
		m.lblNow.text = "Guia de programação indisponível para este canal"
		m.lblNext.text = ""
		m.lblDescTitle.text = chNode.title
		renderColoredDesc("Guia de programação indisponível para este canal.", "", "")
	end if

	m.epgBanner.visible = true
	m.osdTimer.control = "stop"
	m.osdTimer.control = "start"
end sub

sub renderColoredDesc(nowTxt as string, nextHdr as string, nextTxt as string)
	if m.descContent = invalid then return
	while m.descContent.getChildCount() > 0
		m.descContent.RemoveChildIndex(0)
	end while

	m.descScrollY = 0
	m.descContent.translation = [0, 0]
	curY = 0

	lbl1 = CreateObject("roSGNode", "Label")
	lbl1.width = 670
	lbl1.wrap = true
	lbl1.font = "font:SmallSystemFont"
	lbl1.color = "0xF8FAFCFF"
	lbl1.translation = [0, curY]
	lbl1.text = nowTxt
	m.descContent.AppendChild(lbl1)
	curY = curY + lbl1.boundingRect().height + 32

	if nextHdr <> ""
		lblHdr = CreateObject("roSGNode", "Label")
		lblHdr.width = 670
		lblHdr.wrap = true
		lblHdr.font = "font:SmallBoldSystemFont"
		lblHdr.color = "0xFACC15FF"
		lblHdr.translation = [0, curY]
		lblHdr.text = nextHdr
		m.descContent.AppendChild(lblHdr)
		curY = curY + lblHdr.boundingRect().height + 14

		if nextTxt <> ""
			lbl2 = CreateObject("roSGNode", "Label")
			lbl2.width = 670
			lbl2.wrap = true
			lbl2.font = "font:SmallSystemFont"
			lbl2.color = "0x93C5FDFF"
			lbl2.translation = [0, curY]
			lbl2.text = nextTxt
			m.descContent.AppendChild(lbl2)
			curY = curY + lbl2.boundingRect().height + 20
		end if
	end if

	if curY > 585
		m.descMaxScroll = curY - 585
	else
		m.descMaxScroll = 0
	end if
end sub

sub syncListToCurrentChannel()
	if m.list.content = invalid or m.flatChannels.Count() = 0 then return
	if m.currentIndex < 0 or m.currentIndex >= m.flatChannels.Count() then return

	entry = m.flatChannels[m.currentIndex]
	if m.list.content.getChild(0).getChild(0) = invalid
		m.list.jumpToItem = m.currentIndex
	else
		flatListIdx = 0
		for s = 0 to entry.secIdx - 1
			flatListIdx = flatListIdx + m.list.content.getChild(s).getChildCount()
		end for
		flatListIdx = flatListIdx + entry.itemIdx
		m.list.jumpToItem = flatListIdx
	end if
end sub

sub updateEpgBanner()
	if m.currentIndex >= 0 and m.currentIndex < m.flatChannels.Count() then showEpgForNode(m.flatChannels[m.currentIndex].node)
end sub

sub hideOsd()
	if not m.sidebarGroup.visible and not m.descGroup.visible then m.epgBanner.visible = false
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
	if not press then return false

	if not m.sidebarGroup.visible and not m.descGroup.visible
		if key = "up"
			playChannelByIndex(m.currentIndex - 1, false)
			return true
		else if key = "down"
			playChannelByIndex(m.currentIndex + 1, false)
			return true
		else if key = "left" or key = "back"
			syncListToCurrentChannel()
			m.sidebarGroup.visible = true
			m.list.SetFocus(true)
			updateEpgBanner()
			return true
		else if key = "OK"
			updateEpgBanner()
			return true
		else if key = "options"
			showdialog()
			return true
		end if
	else if m.sidebarGroup.visible and not m.descGroup.visible
		if key = "left"
			m.descGroup.visible = true
			m.list.SetFocus(false)
			m.descViewport.SetFocus(true)
			return true
		else if key = "right"
			m.sidebarGroup.visible = false
			m.list.SetFocus(false)
			m.top.SetFocus(true)
			hideOsd()
			return true
		else if key = "options"
			showdialog()
			return true
		end if
	else if m.descGroup.visible
		if key = "down"
			if m.descMaxScroll > 0
				m.descScrollY = m.descScrollY - 80
				if m.descScrollY < -m.descMaxScroll then m.descScrollY = -m.descMaxScroll
				m.descContent.translation = [0, m.descScrollY]
			end if
			return true
		else if key = "up"
			if m.descScrollY < 0
				m.descScrollY = m.descScrollY + 80
				if m.descScrollY > 0 then m.descScrollY = 0
				m.descContent.translation = [0, m.descScrollY]
			end if
			return true
		else if key = "right" or key = "back"
			m.descGroup.visible = false
			m.descViewport.SetFocus(false)
			m.sidebarGroup.visible = true
			m.list.SetFocus(true)
			return true
		else if key = "options"
			showdialog()
			return true
		end if
	end if
	return false
end function

sub checkState()
	if m.video.state = "error"
		m.lblNow.text = "Erro ao reproduzir canal (" + str(m.video.errorCode).Trim() + "): " + m.video.errorMsg
		m.epgBanner.visible = true
	end if
end sub

sub showdialog()
	kd = createObject("roSGNode", "KeyboardDialog")
	kd.backgroundUri = "pkg:/images/rsgde_bg_hd.jpg"
	kd.title = "URL DA PLAYLIST M3U"
	kd.buttons = ["OK", "Restaurar LLS TV", "Salvar"]
	kd.optionsDialog = true
	m.top.dialog = kd
	m.top.dialog.text = m.global.feedurl
	m.top.dialog.keyboard.textEditBox.cursorPosition = len(m.global.feedurl)
	m.top.dialog.keyboard.textEditBox.maxTextLength = 300
	kd.observeFieldScoped("buttonSelected", "onKeyPress")
end sub

sub onKeyPress()
	if m.top.dialog.buttonSelected = 0
		m.global.feedurl = m.top.dialog.text
		m.save_feed_url.control = "RUN"
		m.top.dialog.close = true
		m.get_channel_list.control = "RUN"
	else if m.top.dialog.buttonSelected = 1
		m.top.dialog.text = "__M3U_URL__"
	else if m.top.dialog.buttonSelected = 2
		m.global.feedurl = m.top.dialog.text
		m.save_feed_url.control = "RUN"
	end if
end sub
EOF
sed -i "s|__M3U_URL__|${M3U_URL}|g" "${WORK_DIR}/components/MainScene/MainScene.brs"

# Verifique também os colchetes nos outros arquivos .brs
python3 -c '
for path, reps in [
    ("simple-iptv-edit/components/get_channel_list/get_channel_list.brs", [
        ("maPath.Trim()", "maPath[1].Trim()"),
        ("maGrp <> \"\"", "maGrp[1] <> \"\""),
        ("groupName = maGrp\n", "groupName = maGrp[1]\n"),
        ("tvgId = maId\n", "tvgId = maId[1]\n"),
        ("title = maExtinf\n", "title = maExtinf[2]\n")
    ]),
    ("simple-iptv-edit/components/get_epg/get_epg.brs", [
        ("p.title.GetText()", "p.title[0].GetText()"),
        ("p.desc.GetText()", "p.desc[0].GetText()")
    ]),
    ("simple-iptv-edit/components/MainScene/MainScene.brs", [
        ("m.descContent.translation =\n", "m.descContent.translation = [0, 0]\n"),
        ("lbl1.translation = curY", "lbl1.translation = [0, curY]"),
        ("lblHdr.translation = curY", "lblHdr.translation = [0, curY]"),
        ("lbl2.translation = curY", "lbl2.translation = [0, curY]"),
        ("m.descContent.translation = m.descScrollY", "m.descContent.translation = [0, m.descScrollY]")
    ])
]:
    with open(path, "r", encoding="utf-8") as f: s = f.read()
    for a, b in reps: s = s.replace(a, b)
    with open(path, "w", encoding="utf-8") as f: f.write(s)
'

# Limpa arquivos desnecessarios e empacota o ZIP final
rm -f "${WORK_DIR}/SimpleIPTVRoku.zip" "${WORK_DIR}/1.m3u" "${WORK_DIR}/README.md"
rm -rf "${WORK_DIR}/.git"

rm -f "${FILE_LLS}"
(cd "${WORK_DIR}" && zip -qr "../${FILE_LLS}" .)
rm -rf "${WORK_DIR}"

ls -alh "${FILE_LLS}"
sudo /usr/bin/git_remote.sh "lls-ws.github.io"
