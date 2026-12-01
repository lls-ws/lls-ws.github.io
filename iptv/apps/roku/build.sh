#!/bin/bash
set -e
bash step1_fetch_epg.sh
bash step2_build_ui.sh
bash step3_build_brs.sh
bash step4_pack_zip.sh
