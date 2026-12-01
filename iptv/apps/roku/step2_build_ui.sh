#!/bin/bash
set -e

WORK_DIR="simple-iptv-edit"
XML_NS="http://w3.org"
ROKU_XSD="http://roku.com"

# Garante indices corretos nos arquivos da Parte 1
python3 -c '
p1 = "simple-iptv-edit/components/get_channel_list/get_channel_list.brs"
with open(p1, "r", encoding="utf-8") as f:
    t1 = f.read()
t1 = t1.replace("item.url = maPath.Trim()", "item.url = maPath[1].Trim()")
t1 = t1.replace("maGrp <> \"\"", "maGrp[1] <> \"\"").replace("groupName = maGrp\n", "groupName = maGrp[1]\n")
t1 = t1.replace("tvgId = maId\n", "tvgId = maId[1]\n").replace("title = maExtinf\n", "title = maExtinf[2]\n")
with open(p1, "w", encoding="utf-8") as f:
    f.write(t1)

p2 = "simple-iptv-edit/components/get_epg/get_epg.brs"
with open(p2, "r", encoding="utf-8") as f:
    t2 = f.read()
t2 = t2.replace("titleNodes.GetText()", "titleNodes[0].GetText()")
with open(p2, "w", encoding="utf-8") as f:
    f.write(t2)
'

# Cria MainScene.xml sem Overhang superior e com relogio no banner inferior
cat << 'EOF' > "${WORK_DIR}/components/MainScene/MainScene.xml"
<?xml version="1.0" encoding="UTF-8"?>
<component name="MainScene" extends="Scene" overhangVisible="false" xmlns:xsi="__XML_NS__" xsi:noNamespaceSchemaLocation="__ROKU_XSD__">
<script type="text/brightscript" uri="pkg:/components/MainScene/MainScene.brs"/>
<children>
	<Video id="Video" translation="[0, 0]" width="1920" height="1080" />

	<Group id="sidebarGroup" translation="[40, 20]" visible="true">
		<Rectangle width="620" height="725" color="0x0B0F19E6" />
		<Label text="LLS TV • Canais" translation="[25, 25]" font="font:MediumBoldSystemFont" color="0x38BDF8FF" />
		<LabelList id="list" translation="[25, 95]" itemSize="[570, 56]" numRows="9" sectionDividerTextColor="0x38BDF8FF" focusedColor="0x0B0F19FF" color="0xCBD5E1FF" />
	</Group>

	<Group id="descGroup" translation="[1140, 20]" visible="false">
		<Rectangle width="740" height="790" color="0x0B0F19F2" />
		<Label id="lblDescHeader" text="SINOPSE" translation="[30, 25]" font="font:MediumBoldSystemFont" color="0x38BDF8FF" width="680" />
		<Label id="lblDescTitle" text="" translation="[30, 75]" font="font:MediumBoldSystemFont" color="0xFACC15FF" width="680" wrap="true" maxLines="2" />
		<Group id="descViewport" translation="[30, 175]" clippingRect="[0, 0, 680, 585]" focusable="true"><Group id="descContent" translation="[0, 0]" /></Group>
	</Group>

	<Group id="epgBanner" translation="[40, 825]" visible="false">
		<Rectangle width="1840" height="230" color="0x0B0F19F2" />
		<Label id="lblChannel" text="" translation="[30, 20]" font="font:MediumBoldSystemFont" color="0x38BDF8FF" width="1550" />
		<Label id="lblClock" text="" translation="[1610, 20]" font="font:MediumBoldSystemFont" color="0xE2E8F0FF" width="200" horizAlign="right" />
		<Label id="lblNow" text="Carregando guia..." translation="[30, 70]" font="font:LargeBoldSystemFont" color="0xFACC15FF" width="1780" />
		<Label id="lblNext" text="" translation="[30, 145]" font="font:SmallSystemFont" color="0xE2E8F0FF" width="1780" />
	</Group>

	<Timer id="osdTimer" repeat="false" duration="5" />
	<get_channel_list id="get_channel_list" control="STOP" />
	<get_epg id="get_epg" control="STOP" />
	<save_feed_url id="save_feed_url" control="STOP" />
</children>
</component>
EOF
sed -i "s|__XML_NS__|${XML_NS}|g" "${WORK_DIR}/components/MainScene/MainScene.xml"
sed -i "s|__ROKU_XSD__|${ROKU_XSD}|g" "${WORK_DIR}/components/MainScene/MainScene.xml"

echo "Parte 2 (UI XML) concluida!"
