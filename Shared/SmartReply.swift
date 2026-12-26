import Foundation

// MARK: - SmartReply 智能识别引擎（Swift 版）
//
// 与 Web 端 context_engine.js 同一套规则：用户粘贴对方的话/聊天记录
// （含人物、关系、环境描述），自动识别关系对象 + 意图场景 → 匹配最优模式
// → 从真实话术库中检索最贴合的可发送回复。无需手动选模式。
//
// 语料来源：主 App 用 PersonaStore 已加载的 CorpusDB（避免重复解码占双份内存）；
// 键盘扩展不含 CorpusDB.json（内存保护），改用懒加载的 SmartCorpus.json，
// 只在用户首次使用智能模式时才解码进内存。

struct SmartSuggestion {
    let relationKey: String     // leader / crush / general ...
    let relationName: String    // 领导/上司 / 通用场景
    let relationEm: String      // 👔 / 🎯
    let ranked: [(id: String, score: Double)]      // 模式 Top6
    let replies: [(text: String, mode: String, modeName: String)]  // 可发送回复
}

enum SmartReply {

    // MARK: 语料（懒加载，只加载一次）

    private static let corpus: [String: [String]] = {
        // 主 App：PersonaStore 已解码过 CorpusDB，直接复用
        if !PersonaStore.shared.corpus.isEmpty { return PersonaStore.shared.corpus }
        // 键盘扩展：懒加载精简语料包
        for name in ["SmartCorpus", "CorpusDB"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let db = try? JSONDecoder().decode([String: [String]].self, from: data),
               !db.isEmpty {
                return db
            }
        }
        return [:]
    }()

    static var isReady: Bool { !corpus.isEmpty }

    // MARK: 关系识别词表

    private struct Relation {
        let key: String; let name: String; let em: String; let words: [String]
    }

    private static let rels: [Relation] = [
        Relation(key: "leader", name: "领导/上司", em: "👔", words: ["领导","老板","上司","张总","王总","李总","经理","主管","总监","boss","大老板","一把手"]),
        Relation(key: "gov", name: "体制内", em: "🏛️", words: ["处长","局长","科长","主任","体制","单位","编制","公务员","处里","科里","班子成员","组织","党组"]),
        Relation(key: "colleague", name: "同事", em: "👥", words: ["同事","部门","跨部门","对接","组里","搭档","同组","项目组"]),
        Relation(key: "lover", name: "恋人/对象", em: "💑", words: ["女朋友","女友","老婆","媳妇","男朋友","男友","老公","对象","媳妇儿"]),
        Relation(key: "crush", name: "喜欢的人/暧昧", em: "💗", words: ["暗恋","心动","追她","追他","追的女生","追的男生","追的人","暧昧","暧昧对象","女神","男神","喜欢的人","喜欢的女生","喜欢的男生","相亲对象","她没回","他没回","女生","你是好人","好人卡"]),
        Relation(key: "elder", name: "父母长辈", em: "👴", words: ["爸妈","我爸","我妈","父亲","母亲","长辈","爷爷奶奶","姥姥","姥爷","岳父","岳母","公公","婆婆","老人","叔叔","阿姨","爸爸","妈妈","奶奶","爷爷","外婆","外公","丈母娘","老丈人"]),
        Relation(key: "relative", name: "亲戚", em: "🧧", words: ["亲戚","姑姑","舅舅","大姨","表哥","表姐","堂哥","表弟","过年","催婚","压岁钱","走亲戚"]),
        Relation(key: "friend", name: "朋友", em: "🤝", words: ["朋友","兄弟","哥们","姐妹","闺蜜","老铁","好基友","发小"]),
        Relation(key: "housing", name: "房东/中介", em: "🏠", words: ["房东","中介","租房","房租","押金","看房","房源","户型","买房","卖房","链家","贝壳"]),
        Relation(key: "seller", name: "商家/客服", em: "🛒", words: ["客服","卖家","商家","退款","退货","售后","发货","快递","店铺","客服妹","推销","销售","保险"]),
        Relation(key: "client", name: "客户/合作方", em: "💼", words: ["客户","合作方","甲方","甲方爸爸","乙方","合同","报价","商务","供应商"]),
        Relation(key: "stranger", name: "新认识的人", em: "👋", words: ["刚加上","刚加","刚加的","新加的","第一次聊","不熟","刚认识"]),
    ]

    /// 人物/亲属称谓是强信号；「对象」「朋友」这类泛词是弱信号
    private static let strongWords: Set<String> = ["爸爸","妈妈","奶奶","爷爷","外婆","外公","姥爷","姥姥","舅舅","姑姑","大姨","伯父","领导","老板","经理","主管","总监","房东","中介","客服","闺蜜","兄弟","哥们","女朋友","男朋友","老婆","老公","媳妇","同事","亲戚","甲方","客户","销售","推销","女生","男生","刚加"]

    // MARK: 意图→模式规则（与 JS 版逐条对应）

    private struct Rule { let ids: [String]; let w: Double; let words: [String] }

    private static let rules: [Rule] = [
        /* 职场·私企 */
        Rule(ids: ["bo"], w: 3, words: ["加班","今晚留下","996","007","周日来","周六来","下班之前","赶一下","熬夜赶","周末来","再辛苦一下"]),
        Rule(ids: ["hb"], w: 3, words: ["画饼","期权","跟着我干","好好干","明年给你","上市","愿景","不会亏待你","以后有你的","大项目"]),
        Rule(ids: ["qj"], w: 4, words: ["请假","病假","事假","调休","休假","要回家","医院","带娃","没人带","请长假","住院","照顾","手术"]),
        Rule(ids: ["gz"], w: 2, words: ["汇报","进度怎么样","复盘","总结","周报","日报","向领导汇报","阶段性"]),
        Rule(ids: ["zx"], w: 3, words: ["涨薪","加薪","工资太低","薪资","待遇","谈薪","一年了","调薪"]),
        Rule(ids: ["sg"], w: 4, words: ["甩锅","背锅","是你的问题","都怪你","怎么搞的","责任在","你负责的","不是我的问题"]),
        Rule(ids: ["cr"], w: 3, words: ["批评","挨骂","被骂","检讨","认错","我错了","说说你","怎么回事"]),
        Rule(ids: ["cy"], w: 3, words: ["裁员","优化","毕业","赔偿","N+1","协商解除","裁员名单","补偿方案"]),
        Rule(ids: ["lc"], w: 3, words: ["离职","辞职","提离职","跳槽","走人","交接"]),
        Rule(ids: ["tg"], w: 2, words: ["跨部门","配合一下","协助一下","拉通","对齐","同步一下","推不动","对方部门"]),
        Rule(ids: ["xrs"], w: 2, words: ["新人","刚入职","请教","带带我","第一次做","不懂就问"]),
        Rule(ids: ["jj2"], w: 3, words: ["能不能帮我","帮我个忙","帮个忙","你来做","这个你来","接一下"]),
        Rule(ids: ["qq"], w: 2, words: ["群里","@我","群消息","工作群"]),
        /* 职场·体制内 */
        Rule(ids: ["gh"], w: 2, words: ["收到","落实","贯彻","指示","精神","领导安排","服从"]),
        Rule(ids: ["ly2"], w: 3, words: ["改稿","再改改","材料","稿子","报告再","公文","写个材料","笔杆"]),
        Rule(ids: ["hy"], w: 2, words: ["开会","会议","表态","发言","讨论一下","务虚"]),
        Rule(ids: ["jj3"], w: 3, words: ["提拔","升职","晋升","培养你","重用","考察","谈话","吹风"]),
        Rule(ids: ["dbd"], w: 3, words: ["值班","替班","换班","顶班","排班","周末值班"]),
        Rule(ids: ["dd"], w: 3, words: ["借调","抽调","调动","支援","帮衬"]),
        Rule(ids: ["ltx"], w: 3, words: ["老同志","前辈","老师傅","老员工","老领导"]),
        Rule(ids: ["ck"], w: 3, words: ["窗口","办事","材料","盖章","流程","证明","政务","大厅","办证"]),
        Rule(ids: ["jt"], w: 3, words: ["敬酒","喝酒","酒桌","干杯","挡酒","酒局","饭局"]),
        /* 情感·意图细分 */
        Rule(ids: ["jubiao"], w: 5, words: ["表白","被表白","拒绝表白","不喜欢他","不喜欢她","不想伤害","不想接受他","只想做朋友","你是好人","还是做朋友","做朋友吧","好人卡","我们不合适"]),
        Rule(ids: ["cl","qt"], w: 3, words: ["进展太快","太快了","慢慢来","节奏太快","说在忙","最近在忙","先不聊","要下线","改天聊"]),
        Rule(ids: ["jr","zj"], w: 3.5, words: ["问工资","挣多少钱","工资多少","月薪多少","一个月挣","收入多少"]),
        Rule(ids: ["jubang","jj2"], w: 4, words: ["委婉","不方便去","去不了","推掉","不想去","婉拒"]),
        /* v47 压测补规则 */
        Rule(ids: ["dx","gz"], w: 3, words: ["表扬","夸我","干得漂亮","做得不错","被夸","肯定了我的工作"]),
        Rule(ids: ["sg","gz"], w: 4, words: ["抢功","功劳","说是他做的","把我的成果","署名"]),
        Rule(ids: ["gz","sb"], w: 3, words: ["对公司","想法和建议","有什么想法","你怎么看","提意见"]),
        Rule(ids: ["hc","yw"], w: 4, words: ["战略收缩","降本增效","收缩期","过冬","业务调整","降本"]),
        Rule(ids: ["tg","hc"], w: 3, words: ["你跟领导","你去问","你去跟","反映一下","你去找"]),
        Rule(ids: ["gz","sh"], w: 3, words: ["怎么还没","催进度","还没签","还没回复","问我进度"]),
        Rule(ids: ["gt","sq"], w: 4, words: ["说想我","想你了","说想你","想我了吗"]),
        Rule(ids: ["wh","ld"], w: 3, words: ["冷静一段时间","先冷静","冷静一下"]),
        Rule(ids: ["sq","gt"], w: 3, words: ["答应做我女朋友","答应做我男朋友","同意交往","确定关系","答应在一起"]),
        Rule(ids: ["yy","ht"], w: 3, words: ["答应出去","约出来","同意约","答应周末","答应陪我","周末出去","答应和我","答应一起"]),
        Rule(ids: ["wh","fx"], w: 3, words: ["前任","前女友","前男友","分手后"]),
        Rule(ids: ["wh","fx"], w: 4, words: ["前任","前女友","前男友"]),
        Rule(ids: ["yf"], w: 4, words: ["丈母娘","老丈人","岳父","岳母","公公婆婆","亲家","彩礼","婚事"]),
        Rule(ids: ["hc","zx"], w: 3, words: ["综合评估","已记录","等通知","保持联系","面试结果","简历"]),
        Rule(ids: ["cl","tw","gsq"], w: 3, words: ["为什么对我","为什么对她","为什么对他","对我这么好","对她这么好","对他这么好","这么对我","对我好"]),
        Rule(ids: ["wt"], w: 3, words: ["慰问","探望","住院","生病了","看望","手术"]),
        Rule(ids: ["nz"], w: 3, words: ["述职","年终总结","年终","kpi","绩效","考核"]),
        /* 黑话翻译 */
        Rule(ids: ["hc"], w: 3, words: ["对齐","颗粒度","赋能","抓手","闭环","拉通","沉淀","打法","顶层设计","底层逻辑","组合拳","生态","赛道","内卷","卷","向上管理","对焦","通晒"]),
        Rule(ids: ["yw"], w: 3, words: ["再研究研究","原则上","酌情","高度重视","稳妥推进","另有考虑","先放一放","再议","按程序","看情况"]),
        Rule(ids: ["lyy"], w: 4, words: ["什么意思","啥意思","意思是","言外之意","潜台词","这话什么","怎么理解","你最近很忙","有空来我办公室","再琢磨琢磨","你比较专业","周末有什么安排","你看着办","考虑一下"]),
        Rule(ids: ["kt"], w: 3, words: ["改天","下次一定","有空来玩","再说吧","我尽量","最近比较忙","回头约","有空聚"]),
        Rule(ids: ["sh"], w: 3, words: ["价格面议","战略合作伙伴","隐性成本","另行商议","战略合作","商务条款"]),
        Rule(ids: ["fc"], w: 3, words: ["闹中取静","紧凑三居","刚需","上车盘","诚心卖","采光","满五唯一","笋盘","得房率"]),
        Rule(ids: ["jrx"], w: 3, words: ["理财","基金","股票","稳健","保本","收益","定投","理财经理","年化","风险等级"]),
        Rule(ids: ["qt"], w: 3, words: ["在干嘛","在忙吗","随便","我没生气","你猜","哦哦","嗯嗯","呵呵","改天吧"]),
        /* 情感·破冰与升温 */
        Rule(ids: ["kc","pwb"], w: 2, words: ["你好","在吗","刚加上","第一句","怎么开口","打招呼","陌生","怎么聊"]),
        Rule(ids: ["ly"], w: 4, words: ["加微信","加个微信","联系方式","微信号","留个电话","加一下好友","换个联系方式","交换联系"]),
        Rule(ids: ["yy","sj"], w: 3, words: ["约","见面","出来","看电影","吃饭","喝咖啡","周末有空","哪天方便"]),
        Rule(ids: ["zb"], w: 3, words: ["表白","喜欢你","做我女朋友","做我男朋友","在一起吧","我对你有感觉"]),
        Rule(ids: ["jubiao"], w: 4, words: ["被表白","拒绝表白","他跟我告白","她跟我告白","不喜欢你","只当朋友"]),
        Rule(ids: ["ln"], w: 2, words: ["追女生","撩","吸引她","让她","心动"]),
        Rule(ids: ["lN"], w: 2, words: ["追男生","撩他","吸引他"]),
        Rule(ids: ["gt","tw"], w: 2, words: ["情话","甜","土味","聊什么话题","没话题","接不上话"]),
        Rule(ids: ["pp"], w: 2, words: ["彩虹屁","夸夸","夸她","夸他","好看吗","帅吗","漂亮"]),
        Rule(ids: ["xs"], w: 2, words: ["相亲","第一次见面","见家长","相亲对象"]),
        Rule(ids: ["sq"], w: 2, words: ["撒娇","发嗲","软萌"]),
        Rule(ids: ["ym"], w: 2, words: ["幽默","搞笑一下","活跃气氛"]),
        Rule(ids: ["cl"], w: 2, words: ["推关系","进一步","升温","暧昧期"]),
        Rule(ids: ["dr","gl"], w: 1, words: ["霸气","高冷","冷淡"]),
        /* 情感·热恋与挽回 */
        Rule(ids: ["aj","sy"], w: 3, words: ["道歉","对不起","我错了","原谅","吵架了","和好"]),
        Rule(ids: ["hh"], w: 3, words: ["吵架","降温","情绪激动","气氛僵"]),
        Rule(ids: ["ld"], w: 3, words: ["冷战","不回消息","已读不回","不理我","冷淡了"]),
        Rule(ids: ["wh"], w: 4, words: ["挽回","复合","分手了想","想重新开始","前男","前女"]),
        Rule(ids: ["sa"], w: 3, words: ["失恋","分手了","难过","伤心","哭","安慰","走不出来"]),
        Rule(ids: ["nn"], w: 3, words: ["想你","思念","睡不着","异地","好久不见"]),
        Rule(ids: ["yr"], w: 2, words: ["异地","异地恋","时差","见不到"]),
        Rule(ids: ["wa","wan"], w: 2, words: ["晚安","睡觉","早点休息"]),
        Rule(ids: ["za"], w: 2, words: ["早安","早上好","起床"]),
        Rule(ids: ["jnr"], w: 3, words: ["纪念日","周年","一周年","领证"]),
        Rule(ids: ["shengri"], w: 4, words: ["生日","生日快乐","过生日","蛋糕","礼物送什么"]),
        Rule(ids: ["jz"], w: 2, words: ["爸妈","父母","回家看看","体检","注意身体","天冷","天热","让老人"]),
        Rule(ids: ["jr"], w: 4, words: ["催婚","相亲","什么时候结婚","带对象回来","找对象了没","啥时候办事","找对象","处对象","怎么还不带个回来"]),
        Rule(ids: ["yf"], w: 3, words: ["岳父","岳母","公公","婆婆","亲家","上门"]),
        Rule(ids: ["zj"], w: 3, words: ["说教","为我好","听我的","过来人","别嫌我啰嗦"]),
        Rule(ids: ["qg"], w: 3, words: ["心情不好","emo","崩溃","压力大","烦躁","不开心"]),
        /* 人情世故 */
        Rule(ids: ["sl"], w: 3, words: ["送礼","送什么礼物","礼物","伴手礼","探病带"]),
        Rule(ids: ["fl"], w: 3, words: ["随礼","份子","红包包多少","结婚随","回礼"]),
        Rule(ids: ["hbt"], w: 3, words: ["红包","转账给你","收下吧","压岁"]),
        Rule(ids: ["qr"], w: 3, words: ["求人","麻烦你","托关系","帮忙办","求您"]),
        Rule(ids: ["qr"], w: 4, words: ["降价","压价","预算有限","便宜点","再降一点","优惠一点"]),
        Rule(ids: ["kc"], w: 3, words: ["在吗","在么","找我什么事","有事吗"]),
        Rule(ids: ["dx"], w: 3, words: ["谢谢","感谢","太感谢","多亏你"]),
        Rule(ids: ["mh"], w: 3, words: ["冲突","争执","谈判","谈崩","僵住了"]),
        /* 高频难题 */
        Rule(ids: ["jiebai"], w: 4, words: ["借钱","借点钱","周转","缺钱","手头紧","借我","救急","借车","借出去","借用一下","借我的"]),
        Rule(ids: ["cuihuan"], w: 4, words: ["还钱","欠我","什么时候还","该还","催他","欠款"]),
        Rule(ids: ["judan"], w: 4, words: ["担保","作保","签字担保","贷款担保","连带"]),
        Rule(ids: ["tuifei"], w: 4, words: ["退订","退费","退款","退课","退卡","取消订单","不退","维权"]),
        Rule(ids: ["tuijian"], w: 4, words: ["推销","办卡","了解一下","保险","贷款电话","课程推销","骚扰电话"]),
        Rule(ids: ["bxt"], w: 3, words: ["卖保险","保险推销","亲友卖保险"]),
        /* 砍价 */
        Rule(ids: ["zb2"], w: 3, words: ["中介费","压价","砍价","便宜点","房子贵","租金","议价","这套房"]),
        Rule(ids: ["kf"], w: 3, words: ["优惠","便宜","最低价","包邮","比别家","赠品","客服说"]),
        Rule(ids: ["wl"], w: 3, words: ["噪音","漏水","物业","邻居","扰民","装修吵","物业费"]),
        /* 节日 */
        Rule(ids: ["zhufu"], w: 3, words: ["祝福","节日快乐","新年好","元旦","中秋","节日发"]),
        Rule(ids: ["qixi"], w: 4, words: ["七夕","情人节","520","1314"]),
        Rule(ids: ["zqj"], w: 4, words: ["中秋","国庆","月饼"]),
        Rule(ids: ["shengdan"], w: 4, words: ["圣诞","平安夜"]),
        Rule(ids: ["cj"], w: 4, words: ["春节","过年好","拜年","新年快乐","马年","大年初"]),
        /* 游戏 */
        Rule(ids: ["kh","qd"], w: 3, words: ["开黑","上分","组队","打游戏","一起玩","带带我"]),
        Rule(ids: ["yd"], w: 3, words: ["怼他","喷他","队友坑","对面挑衅","嘴炮"]),
        Rule(ids: ["zs2"], w: 3, words: ["报点","集合","撤退","打龙","指挥","战术"]),
        Rule(ids: ["ds"], w: 2, words: ["游戏里认识","异性玩家","开黑认识"]),
        Rule(ids: ["sl2"], w: 2, words: ["赢了","胜利","carry"]),
        Rule(ids: ["sb2"], w: 2, words: ["输了","太菜","背锅局"]),
        /* 朋友圈/内容 */
        Rule(ids: ["pyq","td"], w: 2, words: ["朋友圈","发圈","文案","打卡","探店"]),
        Rule(ids: ["ms"], w: 3, words: ["好吃","餐厅","味道","点评","探店"]),
        Rule(ids: ["sp"], w: 2, words: ["短视频","抖音","配文","小红书"]),
        Rule(ids: ["lz"], w: 2, words: ["励志","正能量","加油","打气"]),
        Rule(ids: ["cw"], w: 2, words: ["晒娃","晒猫","晒狗","宠物","孩子"]),
        /* 趣味 */
        Rule(ids: ["cangtou"], w: 5, words: ["藏头诗","藏头"]),
        Rule(ids: ["rao"], w: 5, words: ["绕口令"]),
        Rule(ids: ["jielong"], w: 5, words: ["接龙","成语接龙"]),
        Rule(ids: ["cehi"], w: 4, words: ["测试","心理测试","复合几率","测一测"]),
        Rule(ids: ["duji"], w: 3, words: ["毒鸡汤","扎心","人间清醒","反鸡汤"]),
        Rule(ids: ["duanzi"], w: 3, words: ["段子","抖机灵","包袱","逗我笑"]),
        Rule(ids: ["zs"], w: 2, words: ["什么原理","怎么回事","什么知识","冷知识","科普","为什么是","为什么会有"]),
        Rule(ids: ["d1"], w: 2, words: ["怼一下","损他","毒舌","嘴替"]),
        Rule(ids: ["gsq"], w: 2, words: ["高情商","帮我回","如何回复"]),
    ]

    // MARK: 模式名

    static let names: [String: String] = [
        "gt":"甜蜜","ym":"幽默","sq":"深情","dr":"霸总","gl":"高冷","gsq":"高情商","d1":"怼一下","zs":"知识帮回","qg":"情绪安慰",
        "kc":"开场白","pwb":"网聊破冰","ht":"暖场话题","xs":"相亲初聊","pp":"夸夸",
        "ln":"撩女生","lN":"撩男生","tw":"土味情话","cl":"情场老手","sy":"试探心意","yy":"邀约牵线","wa":"晚安话术",
        "wk":"文艺范","nn":"暖男","yr":"异地恋","jnr":"纪念日","aj":"道歉和好","sj":"撒娇","zb":"直球表白",
        "hh":"和好降温","ld":"冷战破冰","wh":"挽回复合","sa":"失恋安慰",
        "gz":"工作汇报","qj":"请假申请","bo":"拒绝加班","zx":"涨薪谈判","cr":"被批认错","hb":"应对画饼","sb":"领导指示","sg":"甩锅应对","tg":"跨部门","qq":"群聊接话","xrs":"新人请教","lc":"离职沟通","jj2":"委婉拒绝","cy":"裁员谈判",
        "gh":"官话回复","ly2":"材料改稿","hy":"会议表态","jj3":"提拔谈话","dbd":"值班替班","ltx":"老同志应对","dd":"借调调动","ck":"窗口办事","jt":"酒桌敬酒","wt":"慰问探望","nz":"年终述职",
        "yw":"官场话解析","hc":"职场黑话翻译","lyy":"领导言外之意","kt":"客套话翻译","qt":"恋爱潜台词","sh":"商务行话","fc":"房产中介行话","jrx":"金融理财行话",
        "sl":"送礼话术","fl":"随礼份子钱","hbt":"红包推让","qr":"求人办事","dx":"答谢感谢","mh":"化解冲突",
        "jz":"家人长辈","jr":"亲戚催婚","yf":"岳父母公婆","zj":"长辈教诲",
        "kf":"线上议价","zb2":"中介砍价","bxt":"保险推销应对","wl":"邻里物业",
        "pyq":"朋友圈短句","td":"探店打卡","ms":"美食点评","sp":"短视频配文","za":"早安问候","wan":"晚安语录","lz":"励志正能量","cw":"晒娃晒宠",
        "zhufu":"分对象祝福","shengri":"生日祝福","qixi":"七夕情人节","zqj":"中秋国庆","cj":"春节拜年","jinian":"纪念日","shengdan":"圣诞元旦",
        "kh":"开黑邀约","qd":"求带请求","yd":"游戏怼人","zs2":"战术沟通","ds":"游戏搭讪","sl2":"胜利嘲讽","sb2":"失败甩锅",
        "jiebai":"借钱婉拒","cuihuan":"催还钱","tuijian":"拒绝推销","tuifei":"退订退费","judan":"拒绝担保","jubang":"拒绝帮忙",
        "duji":"毒鸡汤","duanzi":"段子手","cangtou":"藏头诗","rao":"绕口令","jielong":"接龙","cehi":"测试","jubiao":"拒绝表白",
        "fx":"关系分析",
    ]

    static func name(_ id: String) -> String { names[id] ?? id }

    // MARK: 工具

    private static func bigrams(_ text: String) -> Set<String> {
        let t = text.unicodeScalars.filter {
            ($0.properties.isIdeographic || ($0.value >= 0x30 && $0.value <= 0x39) ||
             ($0.value >= 0x41 && $0.value <= 0x5A) || ($0.value >= 0x61 && $0.value <= 0x7A))
        }
        guard t.count >= 2 else { return [] }
        var out = Set<String>()
        let s = String(t.map { Character($0) })
        var i = s.startIndex
        while i < s.index(before: s.endIndex) {
            let j = s.index(after: i)
            out.insert(String(s[i...j]))
            i = j
        }
        return out
    }

    private static let stopChars: Set<Character> = Set("的我了是在不有和想这那你就他她它吗呢啊吧很也都还被给跟对说会能可以个上们又再把为到着没别")

    private static let noiseRegex = try? NSRegularExpression(
        pattern: "^备注[:：]|^说人话[:：]|^提示[:：]|^示例[:：]|^怎么说[:：]|^分析[:：]|^策略[:：]|^[（(][^）)]{2,14}[）)]|第\\s*\\d+\\s*章|刷新认知|生动形象|咱能不能|要知道|其中最让人|所谓的|网友|段子里|看到网上|^A\\s*[:：]|敬酒大师|请允许我|作为.{0,6}大师|\\[附[^\\]]{0,20}\\]|祝福最好在|随便的人|上床|搂住|从后面|屁股"
    )

    // MARK: 「真人可发」硬过滤
    // 解读体（领导台词'——实际是…）、分析文（本质是/潜台词）、案例题、分版教程体
    // 都不是真人能直接发送的回复，检索时直接跳过。解读本职池豁免。
    private static let decodePools: Set<String> = ["hc","lyy","kt","yw","sh","fc","jrx","fx","qt","d1"]
    private static let whitelistOk: Set<String> = [
        "礼物不用贵，但得有‘我记得’——你随口说过想要的那种。",
        "我怀疑你的本质就是草莓味，甜而不腻。",
        "阿姨您放心，我现在可是“高质量单身选手”——事业刚起步/学习正关键/想多陪父母几年，等哪天我带个对象回来，保证",
        "但别光说'先验收'——退款和导入这两项复测过了才算验收，报表单独排期也得有个日子。"
    ]
    private static let replyHardRegex = try? NSRegularExpression(
        pattern: "['\"“”‘’」』]——|把.{0,14}包装成|潜台词[是：:]|言下之意|翻译[一过]来|本质[上就]?是|他想让你|听着像|套路[是就]|典型话术|话术模板|普遍的看法|【[^】]{0,8}版】|——试探你|——把这条边界|——下次遇到|——你给出|——把主动权|正文\\s*\\d+\\s*章|你可以提供自己|算命大师|教孩子说「请」|长辈催婚一是|不要求拒绝者继续安抚|解释隐私或提供替代帮助|未读消息[,，]?请查收|\\d+ \\| [A-Z] \\| [^|]{2,20} \\||主推话术|沈星|怎样回复比较好|百度知道|惜字如金|层层下压|不堪重负|退休后，老同事|对话三句后"
    )

    private static let kinshipWords = ["舅舅","姑姑","大姨","阿姨","叔叔","伯父","伯母","姥爷","姥姥","岳父","岳母","公公","婆婆","我爸","我妈","爸妈"]

    /// 关系识别：人物/亲属称谓强权重；「不喜欢的女生」「没有领导」这类否定前缀不算命中
    private static func detectRel(_ text: String) -> Relation? {
        var best: Relation? = nil
        var bestHit = 0.0
        for r in rels {
            var hit = 0.0
            for w in r.words {
                var searchRange = text.startIndex..<text.endIndex
                while let range = text.range(of: w, options: [], range: searchRange) {
                    let prev: Character
                    if range.lowerBound > text.startIndex {
                        prev = text[text.index(before: range.lowerBound)]
                    } else {
                        prev = " "
                    }
                    if prev != "不" && prev != "没" && prev != "别" {
                        hit += strongWords.contains(w) ? 2.5 : (w.count >= 3 ? 2 : 1)
                        break
                    }
                    searchRange = range.upperBound..<text.endIndex
                    if searchRange.isEmpty { break }
                }
            }
            if hit > bestHit { bestHit = hit; best = r }
        }
        return bestHit > 0 ? best : nil
    }

    // MARK: 主入口：识别

    static func analyze(_ text: String) -> (relationKey: String, relationName: String, relationEm: String, ranked: [(id: String, score: Double)]) {
        var hits: [String: Double] = [:]
        for r in rules {
            var s = 0.0
            for w in r.words where text.contains(w) {
                s += r.w * (w.count >= 4 ? 1.8 : (w.count >= 2 ? 1.2 : 1))
            }
            if s > 0 { for id in r.ids { hits[id, default: 0] += s } }
        }

        let rel = detectRel(text)
        if let rel = rel {
            let boosts: [String: [String: Double]] = [
                "leader": ["bo":2,"hb":2,"sb":2,"gz":2,"jj3":1.5,"qj":2,"zx":2,"gh":2,"lyy":2,"hc":1.5,"yw":1.5,"ly2":2,"hy":1.5,"nz":1.5,"cy":2,"dbd":2,"dd":2,"ltx":1.5,"jt":2,"ck":1.5],
                "gov": ["gh":2,"ly2":2,"hy":2,"jj3":2,"dbd":2,"dd":2,"ltx":2,"ck":2,"jt":2,"wt":2,"nz":2,"yw":2],
                "colleague": ["sg":2,"tg":2,"jj2":2,"qq":1.5,"bo":1,"xrs":1],
                "lover": ["aj":2,"hh":2,"ld":2,"wh":2,"nn":2,"yr":2,"jnr":2,"gt":2,"sj":2,"wa":2,"sy":2],
                "crush": ["kc":2,"pwb":2,"ly":2,"yy":2,"zb":2,"cl":2,"sy":2,"tw":2,"pp":2],
                "elder": ["jz":3,"zj":3,"yf":3,"jr":2,"zhufu":1.5],
                "relative": ["jr":3,"zj":2,"fl":2,"hbt":2,"cj":2],
                "friend": ["jiebai":2,"cuihuan":2,"kh":2,"d1":2,"duanzi":1.5],
                "housing": ["zb2":3,"fc":3,"wl":2],
                "seller": ["kf":3,"tuifei":3,"tuijian":2,"bxt":2],
                "client": ["sh":3,"hc":2,"qr":2,"sl":2,"jt":1.5],
                "stranger": ["kc":3,"pwb":3,"ly":2,"xs":2],
            ]
            if let b = boosts[rel.key] {
                for (id, v) in b where v > 0 { hits[id, default: 0] += v }
            }
        } else {
            // 兜底：关系词一个都没命中时给通用场景轻加权
            for id in ["gsq","fx","hc","kt"] { hits[id, default: 0] += 1.2 }
        }

        let ranked = hits.map { (id: $0.key, score: ($0.value * 10).rounded() / 10) }
            .sorted { $0.score > $1.score }
            .prefix(6).map { $0 }
        let r = rel ?? Relation(key: "general", name: "通用场景", em: "🎯", words: [])
        return (r.key, r.name, r.em, ranked)
    }

    // MARK: 检索：语料库中挑最贴合的真实回复

    static func retrieve(_ id: String, _ text: String, _ n: Int) -> [String] {
        guard let pool = corpus[id], !pool.isEmpty else { return [] }
        // 解读/翻译本职池豁免「真人可发」硬过滤（其本职内容就是解读文本）
        let isDecode = decodePools.contains(id)
        let q = bigrams(text)

        // 实字重合 bonus：去掉虚词后，回复与输入的重合实字越多越贴
        // 短输入（≤8字，如「在吗」）不去虚词且 bonus 加权——否则关键词被停用词清空
        let trimmed = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\n", with: "")
        let shortIn = trimmed.count <= 8
        let chars = Array(Set(text.filter { c in
            c.unicodeScalars.allSatisfy { $0.properties.isIdeographic } && !(shortIn ? Set<Character>() : stopChars).contains(c)
        }))

        var scored: [(s: String, score: Double)] = []
        for s in pool {
            // 「真人可发」硬过滤：解读体/引语台词/案例题/教程体不是真人回复，直接跳过
            if !isDecode && !whitelistOk.contains(s),
               let re = replyHardRegex,
               re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil {
                continue
            }
            let len = s.count
            var score = 0.0
            if !q.isEmpty {
                let b = bigrams(s)
                let inter = q.filter { b.contains($0) }.count
                score = Double(inter) / Double(max(6, q.count))
            }
            var bonus = 0.0
            if chars.count >= 2 {
                let hit = chars.filter { s.contains($0) }.count
                bonus = Double(hit) / Double(chars.count) * (shortIn ? 1.8 : 0.9)
            }
            // 长度适中优先（12–90 字）
            let lenW: Double = (len >= 12 && len <= 90) ? 1 : (len < 12 ? 0.55 : (len <= 130 ? 0.8 : 0.55))
            // 噪音降权：标注体/AI 味/低俗内容大幅降权
            var noiseW = 1.0
            if let re = noiseRegex, re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil {
                noiseW = 0.12
            }
            // 称谓过滤：回复里的亲属称谓若与输入对不上则降权
            var kinW = 1.0
            let kinHits = kinshipWords.filter { s.contains($0) }
            if !kinHits.isEmpty {
                kinW = kinHits.allSatisfy { text.contains($0) } ? 1 : 0.4
            }
            let sc = (score * 2 + bonus + lenW * (0.5 + Double.random(in: 0...0.5))) * noiseW * kinW
            scored.append((s, sc))
        }
        scored.sort { $0.score > $1.score }

        // 取前 n，跳过与输入完全相同的句子
        let clean = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\n", with: "")
        var out: [String] = []
        for x in scored {
            let t = x.s.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\n", with: "")
            if t == clean { continue }
            out.append(x.s)
            if out.count >= n { break }
        }
        return out
    }

    // MARK: 建议：识别 + 检索一步到位

    static func suggest(text: String, n: Int = 6) -> SmartSuggestion {
        let a = analyze(text)
        var seen = Set<String>()
        var replies: [(text: String, mode: String, modeName: String)] = []
        // 按模式排名加权分配：最贴合的模式出大头的回复，避免不相关池子稀释
        let quota = [4, 2, 1, 1]
        for (i, r) in a.ranked.prefix(4).enumerated() {
            for s in retrieve(r.id, text, quota[min(i, quota.count - 1)]) {
                let k = s.replacingOccurrences(of: " ", with: "")
                if seen.insert(k).inserted {
                    replies.append((s, r.id, name(r.id)))
                }
                if replies.count >= n { break }
            }
            if replies.count >= n { break }
        }
        return SmartSuggestion(relationKey: a.relationKey, relationName: a.relationName,
                               relationEm: a.relationEm, ranked: a.ranked, replies: replies)
    }
}
