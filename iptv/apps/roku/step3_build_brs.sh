#!/bin/bash
set -e

WORK_DIR="simple-iptv-edit"

cat << 'EOF' > "${WORK_DIR}/components/MainScene/MainScene.brs"
sub init()
	m.top.backgroundURI = "pkg:/images/rsgde_bg_hd.jpg"
	m.top.overhangVisible = false
	if m.global.feedurl = invalid or m.global.feedurl = "" then m.global.feedurl = "__M3U_URL__"

	m.save_feed_url = m.top.FindNode("save_feed_url")
	m.get_channel_list = m.top.FindNode("get_channel_list")
	m.get_channel_list.ObserveField("content", "SetContent")
	m.get_epg = m.top.FindNode("get_epg")
	m.get_epg.ObserveField("epgData", "onEpgLoaded")

	m.sidebarGroup = m.top.FindNode("sidebarGroup")
	m.list = m.top.FindNode("list")
	m.list.ObserveField("itemSelected", "onListChannelSelected")
	m.list.ObserveField("itemFocused", "onListChannelFocused")

	m.descGroup = m.top.FindNode("descGroup")
	m.lblDescTitle = m.top.FindNode("lblDescTitle")
	m.descViewport = m.top.FindNode("descViewport")
	m.descContent = m.top.FindNode("descContent")
	m.descScrollY = 0
	m.descMaxScroll = 0

	m.video = m.top.FindNode("Video")
	m.video.ObserveField("state", "checkState")

	m.epgBanner = m.top.FindNode("epgBanner")
	m.lblChannel = m.top.FindNode("lblChannel")
	m.lblClock = m.top.FindNode("lblClock")
	m.lblNow = m.top.FindNode("lblNow")
	m.lblNext = m.top.FindNode("lblNext")

	m.osdTimer = m.top.FindNode("osdTimer")
	m.osdTimer.ObserveField("fire", "hideOsd")

	m.flatChannels = []
	m.currentIndex = 0
	m.epgMap = {}

	updateClock()
	m.get_channel_list.control = "RUN"
	m.get_epg.control = "RUN"

	m.epgRefreshCount = 0
	m.epgClockTimer = CreateObject("roSGNode", "Timer")
	m.epgClockTimer.repeat = true
	m.epgClockTimer.duration = 60
	m.epgClockTimer.ObserveField("fire", "onEpgClockTick")
	m.epgClockTimer.control = "START"
end sub

sub updateClock()
	if m.lblClock = invalid then return
	dt = CreateObject("roDateTime")
	dt.ToLocalTime()
	h = dt.GetHours().ToStr()
	min = dt.GetMinutes().ToStr()
	if len(h) = 1 then h = "0" + h
	if len(min) = 1 then min = "0" + min
	m.lblClock.text = h + ":" + min
end sub

sub onEpgClockTick()
	updateClock()
	m.epgRefreshCount = m.epgRefreshCount + 1
	if m.epgRefreshCount >= 360
		m.epgRefreshCount = 0
		m.get_epg.control = "RUN"
	end if

	if m.sidebarGroup.visible or m.descGroup.visible or m.epgBanner.visible
		chNode = invalid
		if m.sidebarGroup.visible
			idx = getFlatIndexFromList()
			if idx >= 0 and idx < m.flatChannels.Count() then chNode = m.flatChannels[idx].node
		else if m.currentIndex >= 0 and m.currentIndex < m.flatChannels.Count()
			chNode = m.flatChannels[m.currentIndex].node
		end if
		if chNode <> invalid
			wasBannerVisible = m.epgBanner.visible
			showEpgForNode(chNode)
			if not wasBannerVisible and not m.sidebarGroup.visible and not m.descGroup.visible
				m.epgBanner.visible = false
			end if
		end if
	end if
end sub

sub SetContent()
	root = m.get_channel_list.content
	if root = invalid then return
	m.list.content = root
	m.flatChannels = []

	if root.getChildCount() > 0 and root.getChild(0).getChildCount() > 0
		for s = 0 to root.getChildCount() - 1
			sec = root.getChild(s)
			for c = 0 to sec.getChildCount() - 1
				m.flatChannels.Push({ node: sec.getChild(c), secIdx: s, itemIdx: c })
			end for
		end for
	else
		for c = 0 to root.getChildCount() - 1
			m.flatChannels.Push({ node: root.getChild(c), secIdx: 0, itemIdx: c })
		end for
	end if

	m.sidebarGroup.visible = true
	m.descGroup.visible = false
	m.list.SetFocus(true)
	if m.flatChannels.Count() > 0 then playChannelByIndex(0, false)
end sub

sub onEpgLoaded()
	if m.get_epg.epgData <> invalid
		m.epgMap = m.get_epg.epgData
		updateEpgBanner()
	end if
end sub

sub onListChannelFocused()
	idx = getFlatIndexFromList()
	if idx >= 0 and idx < m.flatChannels.Count() then showEpgForNode(m.flatChannels[idx].node)
end sub

sub onListChannelSelected()
	idx = getFlatIndexFromList()
	if idx >= 0 then playChannelByIndex(idx, true)
end sub

function getFlatIndexFromList() as integer
	if m.list.content = invalid then return -1
	if m.list.content.getChild(0).getChild(0) = invalid
		return m.list.itemFocused
	else
		itemRel = m.list.itemFocused
		for i = 0 to m.list.currFocusSection - 1
			itemRel = itemRel - m.list.content.getChild(i).getChildCount()
		end for
		for k = 0 to m.flatChannels.Count() - 1
			if m.flatChannels[k].secIdx = m.list.currFocusSection and m.flatChannels[k].itemIdx = itemRel then return k
		end for
	end if
	return -1
end function

sub playChannelByIndex(idx as integer, closeSidebar as boolean)
	if m.flatChannels.Count() = 0 then return
	if idx < 0 then idx = m.flatChannels.Count() - 1
	if idx >= m.flatChannels.Count() then idx = 0

	m.currentIndex = idx
	content = m.flatChannels[idx].node

	if closeSidebar
		m.descGroup.visible = false
		m.sidebarGroup.visible = false
		m.list.SetFocus(false)
		m.descViewport.SetFocus(false)
		m.top.SetFocus(true)
	end if

	showEpgForNode(content)
	if m.video.content <> invalid and m.video.content.url = content.url then return

	content.streamFormat = "hls"
	content.HttpSendClientCertificates = true
	content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
	m.video.EnableCookies()
	m.video.SetCertificatesFile("common:/certs/ca-bundle.crt")
	m.video.InitClientCertificates()

	m.video.content = content
	m.video.trickplaybarvisibilityauto = false
	m.video.control = "play"
end sub
EOF

echo "Parte 3 (MainScene.brs 1/2) concluida!"
