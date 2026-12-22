import Foundation

// 화면에 나오는 문구를 다섯 가지로 보여 준다: 한국어, 영어, 일본어, 중국어 간체, 중국어 번체.
// 코드에는 한국어 문구를 그대로 적고 L("…") 로 감싼다. 아래 표에서 같은 한국어 문구를 찾아 지금 언어로 바꾼다.
// 표에 없는 문구는 한국어 그대로 나온다(자체 시험이 빠진 것을 잡는다).
// 기록 파일(Log)에 적는 글은 번역하지 않는다. 기록 파일은 기본으로 꺼져 있다.

enum Language: String, CaseIterable {
    case ko, en, ja, zh
    case zhHant = "zh-Hant"     // 중국어 번체(대만·홍콩·마카오). zh 는 간체

    /// 지금 쓰는 언어. 앱이 시작할 때 한 번 정한다(메뉴 같은 것은 만들 때의 언어로 굳는다).
    static var current: Language = .detect()

    /// 설정의 language 값("auto", "ko", "en", "ja", "zh", "zh-Hant")을 언어로 바꾼다.
    static func resolve(_ setting: String) -> Language { Language(rawValue: setting) ?? detect() }

    /// 시스템의 선호 언어 순서에서 처음 맞는 것을 고른다. 넷 중 아무것도 아니면 영어.
    static func detect(_ preferred: [String] = Locale.preferredLanguages) -> Language {
        for tag in preferred {
            let t = tag.lowercased()
            if t.hasPrefix("ko") { return .ko }
            if t.hasPrefix("ja") { return .ja }
            if t.hasPrefix("zh") {
                let traditional = t.contains("hant") || ["zh-tw", "zh-hk", "zh-mo"].contains { t.hasPrefix($0) }
                return traditional ? .zhHant : .zh
            }
            if t.hasPrefix("en") { return .en }
        }
        return .en
    }

    /// 설정 창의 언어 목록에 보일 이름(그 언어로 적는다).
    var nativeName: String {
        switch self {
        case .ko: return "한국어"
        case .en: return "English"
        case .ja: return "日本語"
        case .zh: return "简体中文"
        case .zhHant: return "繁體中文"
        }
    }
}

/// 한국어 문구를 지금 언어로 바꾼다. %@ 나 %d 가 있으면 뒤의 값들을 채운다.
func L(_ korean: String, _ args: CVarArg...) -> String {
    let text = Strings.text(korean, in: Language.current)
    return args.isEmpty ? text : String(format: text, arguments: args)
}

enum Strings {
    static func text(_ korean: String, in language: Language) -> String {
        guard language != .ko, let row = table[korean] else { return korean }
        switch language {
        case .ko: return korean
        case .en: return row.0
        case .ja: return row.1
        case .zh: return row.2
        case .zhHant: return row.3
        }
    }

    /// 한국어 문구: (영어, 일본어, 중국어 간체, 중국어 번체)
    static let table: [String: (String, String, String, String)] = [
        // 메뉴
        "잠시 끄기": ("Pause Gestures", "ジェスチャーを一時停止", "暂停手势", "暫停手勢"),
        "이 앱에서는 끄기": ("Turn Off in This App", "このアプリではオフ", "在此 App 中关闭", "在此 App 中關閉"),
        "‘%@’에서는 끄기": ("Turn Off in “%@”", "「%@」ではオフ", "在“%@”中关闭", "在「%@」中關閉"),
        "로그인할 때 실행": ("Open at Login", "ログイン時に開く", "登录时打开", "登入時打開"),
        "한 손가락으로 누르기·끌기": ("One-Finger Tap and Drag", "1本指でタップ・ドラッグ", "单指轻点与拖移", "單指點一下與拖移"),
        "길게 눌러 우클릭": ("Long Press to Right-Click", "長押しで右クリック", "长按以右键点按", "長按以按右鍵"),
        "두 손가락 톡으로 우클릭": ("Two-Finger Tap to Right-Click", "2本指タップで右クリック", "双指轻点以右键点按", "雙指點一下以按右鍵"),
        "두 손가락으로 확대·축소": ("Pinch to Zoom", "2本指で拡大・縮小", "双指缩放", "雙指縮放"),
        "부드러운 확대": ("Smooth Zoom", "スムーズズーム", "平滑缩放", "平滑縮放"),
        "스크롤 방향 반대로": ("Reverse Scroll Direction", "スクロール方向を逆にする", "反转滚动方向", "反轉捲動方向"),
        "스크롤 관성": ("Scroll Momentum", "慣性スクロール", "惯性滚动", "慣性捲動"),
        "화면 키보드 열기": ("Show On-Screen Keyboard", "スクリーンキーボードを表示", "显示屏幕键盘", "顯示螢幕鍵盤"),
        "화면 키보드 닫기": ("Hide On-Screen Keyboard", "スクリーンキーボードを隠す", "隐藏屏幕键盘", "隱藏螢幕鍵盤"),
        "키보드 닫기": ("Hide Keyboard", "キーボードを隠す", "隐藏键盘", "隱藏鍵盤"),
        "터치 위치 표시": ("Show Touch Points", "タッチ位置を表示", "显示触摸位置", "顯示觸控位置"),
        "설정…": ("Settings…", "設定…", "设置…", "設定…"),
        "기록 열기": ("Open Log", "ログを開く", "打开日志", "打開記錄檔"),
        "설정 파일 열기": ("Open Settings File", "設定ファイルを開く", "打开设置文件", "打開設定檔"),
        "권한 안내 열기": ("Permission Guide", "権限の案内を開く", "打开权限指引", "打開權限說明"),
        "PanelPad 종료": ("Quit PanelPad", "PanelPad を終了", "退出 PanelPad", "結束 PanelPad"),

        // 메뉴의 상태 줄
        "패널을 열지 못함 · 앱을 다시 실행해 주세요": ("Couldn’t open the panel · Please reopen the app", "パネルを開けません · アプリを開き直してください", "无法打开面板 · 请重新打开 App", "無法打開面板 · 請重新打開 App"),
        "입력 모니터링 권한이 필요합니다": ("Input Monitoring permission is required", "「入力監視」の許可が必要です", "需要“输入监控”权限", "需要「輸入監控」權限"),
        "터치 패널을 찾지 못함": ("Touch panel not found", "タッチパネルが見つかりません", "未找到触摸面板", "找不到觸控面板"),
        "손쉬운 사용 권한이 필요합니다": ("Accessibility permission is required", "「アクセシビリティ」の許可が必要です", "需要“辅助功能”权限", "需要「輔助使用」權限"),
        "잠시 꺼 둠 · 한 손가락 터치만 됩니다": ("Paused · Single touch only", "一時停止中 · 1本指タッチのみ", "已暂停 · 仅单指触摸", "已暫停 · 僅限單指觸控"),
        "‘%@’에서는 꺼 둠": ("Off in “%@”", "「%@」ではオフ", "在“%@”中已关闭", "在「%@」中已關閉"),
        "동작 중 · 받은 보고 %d개": ("Running · %d reports received", "動作中 · 受信レポート %d 件", "运行中 · 已接收 %d 条报告", "執行中 · 已接收 %d 筆回報"),
        "이 앱": ("this app", "このアプリ", "此 App", "此 App"),

        // 권한 안내 창
        "PanelPad 권한 안내": ("PanelPad Permission", "PanelPad の権限", "PanelPad 权限", "PanelPad 權限"),
        "손쉬운 사용 권한을 허용해 주세요": ("Allow Accessibility Access", "アクセシビリティを許可してください", "请允许“辅助功能”权限", "請允許「輔助使用」權限"),
        "「설정 열기」로 시스템 설정의 목록을 연 다음, 왼쪽 아이콘을 그 목록으로 끌어다 놓으세요. 목록에 PanelPad가 이미 있으면 스위치만 켜면 됩니다.":
            ("Click “Open Settings” to open the list in System Settings, then drag the icon on the left into that list. If PanelPad is already in the list, just turn on its switch.",
             "「設定を開く」でシステム設定のリストを開き、左のアイコンをそのリストにドラッグしてください。リストに PanelPad がすでにあれば、スイッチをオンにするだけです。",
             "点按“打开设置”打开系统设置中的列表，然后把左侧的图标拖到该列表中。如果列表里已有 PanelPad，只需打开它的开关。",
             "按一下「打開設定」來打開系統設定中的列表，然後將左側的圖像拖到該列表中。如果列表中已有 PanelPad，只要打開它的開關即可。"),
        "목록으로 끌어다 놓기": ("Drag into the list", "リストにドラッグ", "拖到列表中", "拖到列表中"),
        "설정 열기": ("Open Settings", "設定を開く", "打开设置", "打開設定"),
        "문제가 생겼나요?": ("Having trouble?", "うまくいきませんか？", "遇到问题了吗？", "遇到問題了嗎？"),
        "목록에 앱이 보이지 않으면 눌러 주세요. 시스템이 직접 목록에 올립니다.":
            ("Click this if the app does not appear in the list. macOS will add it for you.",
             "リストにアプリが表示されないときに押してください。macOS がリストに追加します。",
             "如果列表中没有看到 App，请点按这里。macOS 会把它加入列表。",
             "如果列表中沒有看到 App，請按這裡。macOS 會將它加入列表。"),
        "입력 모니터링": ("Input Monitoring", "入力監視", "输入监控", "輸入監控"),
        "손쉬운 사용": ("Accessibility", "アクセシビリティ", "辅助功能", "輔助使用"),
        "터치 패널이 보내는 신호를 읽는 데 씁니다.": ("Used to read signals from the touch panel.", "タッチパネルからの信号を読むために使います。", "用于读取触摸面板发出的信号。", "用於讀取觸控面板送出的訊號。"),
        "스크롤·클릭·단축키를 보내는 데 씁니다.": ("Used to send scrolls, clicks, and shortcuts.", "スクロール・クリック・ショートカットを送るために使います。", "用于发送滚动、点按和快捷键。", "用於送出捲動、點按和快速鍵。"),
        "허용됨": ("Allowed", "許可済み", "已允许", "已允許"),
        "아직 꺼져 있음": ("Not allowed yet", "まだオフ", "尚未允许", "尚未允許"),
        "입력 모니터링도 따로 켜야 합니다. 같은 방법으로 추가해 주세요. 시스템이 앱을 다시 열지 물으면 어느 쪽을 골라도 됩니다.":
            ("Input Monitoring also needs to be turned on. Add it the same way. If the system asks to reopen the app, either choice is fine.",
             "「入力監視」も別にオンにする必要があります。同じ方法で追加してください。システムがアプリを開き直すか尋ねたら、どちらを選んでも構いません。",
             "还需要单独打开“输入监控”。请用同样的方法添加。如果系统询问是否重新打开 App，选哪个都可以。",
             "還需要另外打開「輸入監控」。請用同樣的方法加入。如果系統詢問是否重新打開 App，選哪一個都可以。"),
        "권한이 켜지면 앱이 알아서 시작합니다.": ("The app starts by itself once the permission is on.", "許可がオンになると、アプリは自動的に始まります。", "权限打开后，App 会自动开始工作。", "權限打開後，App 會自動開始運作。"),
        "준비되었습니다. 이제 터치 제스처를 쓸 수 있습니다.": ("All set. Touch gestures are ready to use.", "準備ができました。タッチジェスチャーを使えます。", "已就绪，现在可以使用触摸手势了。", "已就緒，現在可以使用觸控手勢了。"),
        "허용되었습니다. 적용하려고 앱을 다시 시작합니다…": ("Permission granted. Reopening the app to apply…", "許可されました。適用するためアプリを開き直します…", "已授权。正在重新打开 App 以生效…", "已授權。正在重新打開 App 以生效…"),
        "권한은 허용됐지만 패널을 열지 못했습니다. 메뉴에서 종료한 뒤 다시 실행해 주세요.":
            ("Permission was granted, but the panel couldn’t be opened. Quit from the menu and open the app again.",
             "許可されましたが、パネルを開けませんでした。メニューから終了して、もう一度開いてください。",
             "已授权，但无法打开面板。请从菜单退出后重新打开。",
             "已授權，但無法打開面板。請從選單結束後重新打開。"),

        // 제스처 이름
        "세 손가락 왼쪽으로": ("Three fingers left", "3本指で左へ", "三指向左", "三指向左"),
        "세 손가락 오른쪽으로": ("Three fingers right", "3本指で右へ", "三指向右", "三指向右"),
        "세 손가락 위로": ("Three fingers up", "3本指で上へ", "三指向上", "三指向上"),
        "세 손가락 아래로": ("Three fingers down", "3本指で下へ", "三指向下", "三指向下"),
        "네 손가락 왼쪽으로": ("Four fingers left", "4本指で左へ", "四指向左", "四指向左"),
        "네 손가락 오른쪽으로": ("Four fingers right", "4本指で右へ", "四指向右", "四指向右"),
        "네 손가락 위로": ("Four fingers up", "4本指で上へ", "四指向上", "四指向上"),
        "네 손가락 아래로": ("Four fingers down", "4本指で下へ", "四指向下", "四指向下"),
        "네 손가락 오므리기": ("Four-finger pinch", "4本指でピンチ", "四指捏合", "四指捏合"),
        "네 손가락 벌리기": ("Four-finger spread", "4本指で広げる", "四指张开", "四指張開"),
        "세 손가락 톡": ("Three-finger tap", "3本指でタップ", "三指轻点", "三指點一下"),
        "네 손가락 톡": ("Four-finger tap", "4本指でタップ", "四指轻点", "四指點一下"),
        "왼쪽 끝에서 안으로": ("In from the left edge", "左端から内側へ", "从左边缘向内", "從左邊緣向內"),
        "오른쪽 끝에서 안으로": ("In from the right edge", "右端から内側へ", "从右边缘向内", "從右邊緣向內"),
        "위쪽 끝에서 안으로": ("In from the top edge", "上端から内側へ", "从上边缘向内", "從上邊緣向內"),
        "아래쪽 끝에서 안으로": ("In from the bottom edge", "下端から内側へ", "从下边缘向内", "從下邊緣向內"),
        "세 손가락 쓸기": ("Three-finger swipe", "3本指スワイプ", "三指轻扫", "三指滑動"),
        "네 손가락 쓸기": ("Four-finger swipe", "4本指スワイプ", "四指轻扫", "四指滑動"),
        "네 손가락 이상 오므리기·벌리기": ("Pinch and spread, four or more fingers", "4本指以上のピンチ・スプレッド", "四指及以上捏合与张开", "四指以上捏合與張開"),
        "톡 치기": ("Taps", "タップ", "轻点", "點一下"),
        "화면 가장자리": ("Screen edges", "画面の端", "屏幕边缘", "螢幕邊緣"),

        // 동작 이름
        "없음": ("None", "なし", "无", "無"),
        "현재 앱의 창 모아 보기": ("App Exposé", "App Exposé", "App Exposé", "App Exposé"),
        "바탕화면 보기": ("Show Desktop", "デスクトップを表示", "显示桌面", "顯示桌面"),
        "앱 목록": ("Apps", "アプリ", "应用列表", "App 列表"),
        "왼쪽 데스크톱": ("Desktop to the Left", "左のデスクトップ", "左侧桌面", "左側桌面"),
        "오른쪽 데스크톱": ("Desktop to the Right", "右のデスクトップ", "右侧桌面", "右側桌面"),
        "알림 센터": ("Notification Center", "通知センター", "通知中心", "通知中心"),
        "화면 키보드": ("On-Screen Keyboard", "スクリーンキーボード", "屏幕键盘", "螢幕鍵盤"),
        "단축키 직접 입력": ("Custom Shortcut", "ショートカットを入力", "自定快捷键", "自訂快速鍵"),
        "단축키 %@": ("Shortcut %@", "ショートカット %@", "快捷键 %@", "快速鍵 %@"),

        // 화면 키보드의 안내 문구
        "메뉴에서 “화면 키보드”를 다시 누르면 키보드가 사라집니다.":
            ("Choose “On-Screen Keyboard” in the menu again to hide the keyboard.",
             "メニューでもう一度「スクリーンキーボード」を選ぶとキーボードが消えます。",
             "在菜单中再次选择“屏幕键盘”即可隐藏键盘。",
             "在選單中再次選擇「螢幕鍵盤」即可隱藏鍵盤。"),
        "“%@”을 한 번 더 하면 키보드가 사라집니다.":
            ("Do “%@” again to hide the keyboard.", "もう一度「%@」をするとキーボードが消えます。", "再做一次“%@”即可隐藏键盘。",
             "再做一次「%@」即可隱藏鍵盤。"),

        // 설정 창
        "PanelPad 설정": ("PanelPad Settings", "PanelPad 設定", "PanelPad 设置", "PanelPad 設定"),
        "일반": ("General", "一般", "通用", "一般"),
        "제스처": ("Gestures", "ジェスチャー", "手势", "手勢"),
        "터치 표시": ("Touch indicator", "タッチ表示", "触摸指示", "觸控指示"),
        "손가락이 닿은 자리 표시": ("Show where fingers touch", "指が触れた位置を表示", "显示手指触摸的位置", "顯示手指觸控的位置"),
        "크기": ("Size", "サイズ", "大小", "大小"),
        "진하기": ("Opacity", "濃さ", "不透明度", "不透明度"),
        "동작 조정": ("Tuning", "動作の調整", "手感调节", "手感調整"),
        "길게 누르기": ("Long press", "長押し", "长按", "長按"),
        "스크롤 빠르기": ("Scroll speed", "スクロールの速さ", "滚动速度", "捲動速度"),
        "확대 빠르기": ("Zoom speed", "ズームの速さ", "缩放速度", "縮放速度"),
        "스와이프 거리": ("Swipe distance", "スワイプ距離", "轻扫距离", "滑動距離"),
        "언어": ("Language", "言語", "语言", "語言"),
        "터치 패널": ("Touch panel", "タッチパネル", "触摸面板", "觸控面板"),
        "연결된 화면": ("Display", "ディスプレイ", "显示器", "顯示器"),
        "터치로 화면 찾기": ("Find display by touch", "タッチでディスプレイを探す", "通过触摸查找显示器", "以觸控尋找顯示器"),
        "찾기": ("Find", "探す", "查找", "尋找"),
        "취소": ("Cancel", "キャンセル", "取消", "取消"),
        "크기 모름": ("size unknown", "サイズ不明", "尺寸未知", "尺寸不明"),
        "이 화면이 터치 화면이면 동그라미를 터치하세요":
            ("If this is your touch screen, touch the circle", "この画面がタッチ画面なら、円をタッチしてください",
             "如果这是触摸屏，请触摸圆圈", "如果這是觸控螢幕，請觸碰圓圈"),
        "터치가 되지 않는 화면은 그대로 두면 됩니다.":
            ("Leave the screens that don't respond to touch as they are.", "タッチに反応しない画面はそのままで構いません。",
             "不支持触摸的屏幕无需操作。", "不支援觸控的螢幕無須操作。"),
        "이 화면을 터치 화면으로 정했습니다":
            ("This display is now your touch screen", "この画面をタッチ画面に設定しました", "已将此屏幕设为触摸屏", "已將此螢幕設為觸控螢幕"),
        "동그라미 안을 터치해 주세요": ("Touch inside the circle", "円の中をタッチしてください", "请触摸圆圈内部", "請觸碰圓圈內部"),
        "자동": ("Automatic", "自動", "自动", "自動"),
        "초": ("s", "秒", "秒", "秒"),
        "배": ("×", "倍", "倍", "倍"),
        "기본값으로": ("Reset to Defaults", "デフォルトに戻す", "恢复默认", "回復預設值"),
        "예: cmd+opt+d": ("e.g. cmd+opt+d", "例: cmd+opt+d", "例如 cmd+opt+d", "例如 cmd+opt+d"),
        "바꾸는 즉시 적용됩니다. 거리는 화면의 실제 크기(mm)로 재고, 키보드 크기는 화면 너비 대비입니다.":
            ("Changes apply immediately. Distances are measured on the screen's physical size (mm); keyboard size is relative to the screen width.",
             "変更はすぐに反映されます。距離は画面の実寸(mm)で測り、キーボードのサイズは画面の幅に対する割合です。",
             "更改会立即生效。距离按屏幕的实际尺寸（毫米）计算，键盘大小相对于屏幕宽度。",
             "更動會立即生效。距離依螢幕的實際尺寸（公釐）計算，鍵盤大小則相對於螢幕寬度。"),
        "기본 동작은 Mac 트랙패드의 기본 제스처와 같습니다. 가장자리 쓸기는 동작을 고른 가장자리에서만 켜집니다. 데스크톱 전환은 시스템 설정의 ‘왼쪽/오른쪽 Space로 이동’ 단축키가 켜져 있어야 합니다. 단축키는 cmd, opt, ctrl, shift 와 키 하나를 + 로 이어 적습니다.":
            ("Defaults match the Mac trackpad gestures. An edge swipe is active only on edges with an action. Switching desktops requires the “Move left/right a space” shortcuts to be on in System Settings. Write shortcuts as cmd, opt, ctrl, shift and one key joined with +.",
             "デフォルトは Mac のトラックパッドのジェスチャーと同じです。端からのスワイプは、動作を選んだ端でのみ有効です。デスクトップの切り替えには、システム設定の「左/右の操作スペースに移動」ショートカットをオンにする必要があります。ショートカットは cmd、opt、ctrl、shift とキー1つを + でつないで書きます。",
             "默认动作与 Mac 触控板手势一致。边缘轻扫只在选了动作的边缘生效。切换桌面需要在系统设置中打开“向左/向右移动一个空间”快捷键。快捷键的写法是用 + 连接 cmd、opt、ctrl、shift 和一个按键。",
             "預設動作與 Mac 觸控式軌跡板的手勢相同。邊緣滑動只在選了動作的邊緣生效。切換桌面需要在系統設定中打開「向左/向右移動一個空間」快速鍵。快速鍵的寫法是用 + 連接 cmd、opt、ctrl、shift 和一個按鍵。"),
        "제스처에 포인터를 올리면 어떻게 하는 동작인지 보여 줍니다.":
            ("Point at a gesture to see how it is done.",
             "ジェスチャーにポインタを合わせると、その操作のやり方が表示されます。",
             "将指针移到手势上，即可查看该手势的做法。",
             "將指標移到手勢上，即可查看該手勢的做法。"),

        // 정보
        "정보": ("About", "情報", "关于", "關於"),
        "버전 %@": ("Version %@", "バージョン %@", "版本 %@", "版本 %@"),
        "외장 터치 화면에서 쓰는 Mac 트랙패드 제스처":
            ("Mac trackpad gestures for external touch screens",
             "外付けタッチスクリーンで使う Mac のトラックパッドジェスチャー",
             "在外接触摸屏上使用 Mac 触控板手势",
             "在外接觸控螢幕上使用 Mac 觸控式軌跡板手勢"),
        "만든 사람": ("Made by", "制作", "制作", "製作"),
        "제작": ("Creator", "作者", "作者", "作者"),
        "함께 만든 AI": ("Built together with", "共同制作の AI", "协作 AI", "協作 AI"),
        "만든 도구": ("Built with", "使用したツール", "使用的工具", "使用的工具"),
        "개발 언어": ("Programming language", "開発言語", "开发语言", "開發語言"),
        "개발 도구": ("Development tool", "開発ツール", "开发工具", "開發工具"),
        "라이선스": ("License", "ライセンス", "许可证", "授權條款"),
        "저작권": ("Copyright", "著作権", "版权", "版權"),
        "소스 코드": ("Source code", "ソースコード", "源代码", "原始碼"),
        "GitHub에서 보기": ("View on GitHub", "GitHub で見る", "在 GitHub 上查看", "在 GitHub 上查看"),
        "누구나 자유롭게 쓰고, 고치고, 나눌 수 있는 MIT 라이선스 소프트웨어입니다.":
            ("Free software under the MIT License. Anyone may use, modify and share it.",
             "MIT ライセンスのフリーソフトウェアです。誰でも自由に使用、変更、再配布できます。",
             "采用 MIT 许可证的自由软件。任何人都可以自由使用、修改和分发。",
             "採用 MIT 授權條款的自由軟體。任何人都可以自由使用、修改和散布。"),

        // 터치 인식 검증
        "검증": ("Verify", "検証", "检测", "檢測"),
        "터치 인식 검증…": ("Verify Touch Input…", "タッチ認識を検証…", "检测触摸识别…", "檢測觸控辨識…"),
        "화면을 터치해 보세요": ("Touch the screen", "画面にタッチしてみてください", "请触摸屏幕", "請觸碰螢幕"),
        "손가락 %d개": ("%d fingers", "指 %d 本", "%d 根手指", "%d 根手指"),
        "기기": ("Device", "デバイス", "设备", "裝置"),
        "최대 손가락 수": ("Maximum fingers", "最大同時タッチ数", "最多手指数", "最多手指數"),
        "여러 손가락 방식": ("Multi-touch mode", "マルチタッチモード", "多点触控模式", "多點觸控模式"),
        "켜짐": ("On", "オン", "已打开", "已開啟"),
        "꺼짐": ("Off", "オフ", "已关闭", "已關閉"),
        "설정 없음": ("No setting", "設定なし", "无此设置", "無此設定"),
        "보고 빈도": ("Report rate", "レポート頻度", "报告频率", "回報頻率"),
        "초당 %d회": ("%d per second", "毎秒 %d 回", "每秒 %d 次", "每秒 %d 次"),
        "인식된 동작": ("Recognized gestures", "認識された操作", "已识别的动作", "已辨識的動作"),
        "아직 인식된 동작이 없습니다": ("Nothing recognized yet", "まだ認識された操作はありません", "尚未识别到动作", "尚未辨識到動作"),
        "누르기": ("Tap", "タップ", "轻点", "點一下"),
        "끌기": ("Drag", "ドラッグ", "拖移", "拖移"),
        "우클릭": ("Right click", "右クリック", "右键点按", "按右鍵"),
        "확대·축소": ("Zoom", "拡大/縮小", "缩放", "縮放"),
        "두 손가락 스크롤": ("Two-finger scroll", "2本指スクロール", "双指滚动", "雙指捲動"),
        "실행하지 못함": ("could not run", "実行できませんでした", "未能执行", "無法執行"),
        "기록": ("Log", "ログ", "日志", "記錄檔"),
        "기록 파일 남기기": ("Write a log file", "ログファイルを残す", "写入日志文件", "寫入記錄檔"),
        "진단 내용 복사": ("Copy Diagnostics", "診断内容をコピー", "拷贝诊断信息", "拷貝診斷資訊"),
        "복사했습니다": ("Copied", "コピーしました", "已拷贝", "已拷貝"),
        "기록 파일은 문제를 알릴 때만 켜세요. 터치한 좌표와 인식된 동작이 이 Mac의 파일에 적히며, 다른 곳으로 보내지 않습니다. ‘진단 내용 복사’는 기기 정보와 위 목록을 클립보드에 담습니다.":
            ("Turn the log file on only when reporting a problem. It writes touch coordinates and recognized gestures to a file on this Mac and sends nothing anywhere. Copy Diagnostics puts the device details and the list above on the clipboard.",
             "ログファイルは問題を報告するときだけオンにしてください。タッチした座標と認識された操作がこの Mac のファイルに書き込まれ、外部には送信されません。「診断内容をコピー」は、デバイス情報と上の一覧をクリップボードにコピーします。",
             "仅在反馈问题时打开日志文件。触摸坐标和已识别的动作会写入这台 Mac 上的文件，不会发送到任何地方。“拷贝诊断信息”会把设备信息和上面的列表放到剪贴板。",
             "僅在回報問題時打開記錄檔。觸控座標和已辨識的動作會寫入這台 Mac 上的檔案，不會傳送到任何地方。「拷貝診斷資訊」會把裝置資訊和上面的列表放到剪貼板。"),
    ]
}
