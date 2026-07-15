# ゲーム開発の入口。
#   make run    … アドベンチャーを起動する(矢印移動・Z/クリックで会話・F1 でリロード)
#   make test   … テストを実行する
#   make build  … 実行できる形にビルドする
#   make check  … 型検査だけ走らせる(一番速い確認)
#   make bench  … 代表 2 場面を焼いて golden/*.png とバイト比較(回帰検証)
#   make golden … いまの gallery/*.png を新しい golden として祝福する

.PHONY: run test build check bench golden

run:
	flix run

test:
	JAVA_TOOL_OPTIONS="-Djava.awt.headless=true" flix test

build:
	flix build

check:
	flix check

bench:
	JAVA_TOOL_OPTIONS="-Djava.awt.headless=true" flix run --entrypoint Shot.all
	@ok=1; \
	for name in scene alley; do \
		if cmp -s gallery/$$name.png golden/$$name.png; then \
			echo "bench OK: gallery/$$name.png is byte-identical to golden/$$name.png"; \
		else \
			echo "bench FAILED: gallery/$$name.png differs from golden/$$name.png."; ok=0; \
		fi; \
	done; \
	if [ $$ok -eq 0 ]; then \
		echo "Inspect both images; if the change is intentional, bless it with: make golden"; \
		exit 1; \
	fi

golden:
	cp gallery/scene.png golden/scene.png
	cp gallery/alley.png golden/alley.png
	@echo "blessed: golden/*.png updated from gallery/*.png"
