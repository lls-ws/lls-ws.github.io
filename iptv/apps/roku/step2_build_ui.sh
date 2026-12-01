#!/bin/bash
set -e

WORK_DIR="simple-iptv-edit"
XML_NS="http://w3.org"
ROKU_XSD="http://roku.com"

cat << 'EOF' > "${WORK_DIR}/components/MainScene/MainScene.xml"
<?xml version="1.0" encoding="UTF-8"?>
<component name="MainScene" extends="Scene" overhangVisible="false" xmlns:xsi="__XML_NS__" xsi:noNamespaceSchemaLocation="__ROKU_XSD__">
<script type="text/brightscript" uri="pkg:/components/MainScene/MainScene.brs"/>
<children>
	<Video id="Video" translation="_0_0_" width="1920" height="1080" />

	<Group id="sidebarGroup" translation="_40_20_" visible="true">
		<Rectangle width="620" height="790" color="0x0B0F19E6" />
		<Label text="LLS TV • Canais" translation="_25_25_" font="font:MediumBoldSystemFont" color="0x38BDF8FF" />
		<LabelList id="list" translation="_25_85_" itemSize="_570_52_" numRows="9" clippingRect="_0_0_570_660_" clippingRect="_0_0_570_560_" sectionDividerTextColor="0x38BDF8FF" focusedColor="0x0B0F19FF" color="0xCBD5E1FF" />
	</Group>

	<Group id="descGroup" translation="_1140_20_" visible="false">
		<Rectangle width="740" height="790" color="0x0B0F19F2" />
		<Label id="lblDescHeader" text="SINOPSE" translation="_30_25_" font="font:MediumBoldSystemFont" color="0x38BDF8FF" width="680" />
		<Label id="lblDescTitle" text="" translation="_30_75_" font="font:MediumBoldSystemFont" color="0xFACC15FF" width="680" wrap="true" maxLines="2" />
		<Group id="descViewport" translation="_30_175_" clippingRect="_0_0_680_585_" focusable="true"><Group id="descContent" translation="_0_0_" /></Group>
	</Group>

	<Group id="epgBanner" translation="_40_825_" visible="false">
		<Rectangle width="1840" height="230" color="0x0B0F19F2" />
		<Label id="lblChannel" text="" translation="_30_20_" font="font:MediumBoldSystemFont" color="0x38BDF8FF" width="1550" />
		<Label id="lblClock" text="" translation="_1610_20_" font="font:MediumBoldSystemFont" color="0xE2E8F0FF" width="200" horizAlign="right" />
		<Label id="lblNow" text="Carregando guia..." translation="_30_70_" font="font:LargeBoldSystemFont" color="0xFACC15FF" width="1780" />
		<Label id="lblNext" text="" translation="_30_145_" font="font:SmallSystemFont" color="0xE2E8F0FF" width="1780" />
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

python3 -c '
import re
p = "simple-iptv-edit/components/MainScene/MainScene.xml"
with open(p, "r", encoding="utf-8") as f:
    txt = f.read()
txt = re.sub(r"\"_([0-9_]+)_\"", lambda m: "\"[" + m.group(1).replace("_", ", ") + "]\"", txt)
with open(p, "w", encoding="utf-8") as f:
    f.write(txt)
'

echo "Parte 2 (UI XML) concluida!"
