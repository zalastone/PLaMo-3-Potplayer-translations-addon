/*
    PotPlayer real-time subtitle translation via OpenAI-compatible LLMs.
    PotPlayer 实时字幕翻译（适配 OpenAI 兼容接口）。
    Configure the API endpoint below, then set the model name and API key
    through PotPlayer's login dialog when activating the script.
    在下方“核心用户配置区”填写接口地址，模型与 API Key 请通过 PotPlayer 登录窗口设置。
*/

/* ========================  核心用户配置区  ======================== */
string CFG_API_URL = "";              // Example 示例: http://127.0.0.1:8000/v1/chat/completions
string CFG_DEFAULT_API_KEY = "";      // Optional 默认留空: set it in PotPlayer login dialog / 登录时填写
string CFG_DEFAULT_MODEL_NAME = "";   // Optional 默认留空: set it in PotPlayer login dialog / 登录时填写
float  OVERRIDE_TEMPERATURE = -1.0;  // Use model default when <0 / 小于 0 时使用模型默认温度

bool  CTX_ENABLE              = true;
int   CTX_MAX_ITEMS           = 6;
int   CTX_MAX_CHARS           = 1800;
bool  CTX_INCLUDE_TRANSLATION = true;   // Store paired samples safely 记“原文→译文”的成对样例

/* ======================  插件元信息（重命名） ====================== */
string GetTitle() {
    return "{$CP949=PotPlayer OpenAI 호환 번역$}{$CP950=PotPlayer OpenAI 兼容翻譯$}{$CP0=PotPlayer OpenAI-Compatible Translate$}";
}
string GetVersion() { return "1.2"; }
string GetDesc() {
    return "{$CP949=OpenAI 호환 API 연동 실시간 자막 번역$}"
           "{$CP950=透過 OpenAI 兼容 API 進行實時字幕翻譯$}"
           "{$CP0=Real-time subtitle translation via OpenAI-compatible API$}";
}
string GetLoginTitle() { return "{$CP949=모델 구성$}{$CP950=模型配置$}{$CP0=Model Configuration$}"; }
string GetLoginDesc() {
    string example = CFG_DEFAULT_MODEL_NAME; if (example == "") example = "your_model_name";
    return "{$CP949=PotPlayer 로그인 창에서 모델 이름을 입력하세요 (예: " + example + ").$}"
           "{$CP950=請在 PotPlayer 登入視窗輸入模型名稱（例如 " + example + "）。$}"
           "{$CP0=Enter the model name in PotPlayer's login dialog (e.g., " + example + ").$}";
}
string GetUserText() {
    return "{$CP949=모델 이름 (현재: " + selected_model + ")$}"
           "{$CP950=模型名稱 (目前: " + selected_model + ")$}"
           "{$CP0=Model Name (Current: " + selected_model + ")$}";
}
string GetPasswordText() { return "{$CP949=API 키 (로그인 창에서 설정):$}{$CP950=API 金鑰（於登入視窗設定）:$}{$CP0=API Key (set in login dialog):$}"; }

/* ======================  运行期与持久化变量  ====================== */
string api_url = CFG_API_URL;
string api_key = "";
string selected_model = "";
string UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)";

array<string> ctx_src; // Previous source lines 过去 N 条原文
array<string> ctx_tgt; // Previous translations 过去 N 条译文（可选）

/* 语言表（保持原有） */
array<string> LangTable =
{
    "Auto","af","sq","am","ar","hy","az","eu","be","bn","bs","bg","ca",
    "ceb","ny","zh-CN","zh-TW","co","hr","cs","da","nl","en","eo","et","tl","fi","fr",
    "fy","gl","ka","de","el","gu","ht","ha","haw","he","hi","hmn","hu","is","ig","id","ga","it","ja","jw","kn","kk","km",
    "ko","ku","ky","lo","la","lv","lt","lb","mk","ms","mg","ml","mt","mi","mr","mn","my","ne","no","ps","fa","pl","pt",
    "pa","ro","ru","sm","gd","sr","st","sn","sd","si","sk","sl","so","es","su","sw","sv","tg","ta","te","th","tr","uk",
    "ur","uz","vi","cy","xh","yi","yo","zu"
};
array<string> GetSrcLangs(){ array<string> r=LangTable; return r; }
array<string> GetDstLangs(){ array<string> r=LangTable; return r; }

/* ==========================  小工具函数  ========================== */
array<string> SplitString(const string &in s, const string &in sep){
    array<string> parts; int n=s.length(), m=sep.length(); if(m<=0){parts.insertLast(s);return parts;}
    int last=0, i=0; while(i+m<=n){ bool ok=true; for(int j=0;j<m;j++){ if(s.substr(i+j,1)!=sep.substr(j,1)){ok=false;break;} }
        if(ok){ parts.insertLast(s.substr(last,i-last)); i+=m; last=i; } else { i++; } }
    if(last<=n) parts.insertLast(s.substr(last,n-last));
    return parts;
}

string JsonEscape(const string &in input){
    string s = input;
    s.replace("\\","\\\\");
    s.replace("\"","\\\"");
    s.replace("\n","\\n");
    s.replace("\r","\\r");
    s.replace("\t","\\t");
    return s;
}
string TrimBoth(const string &in s){
    int L=0, R=int(s.length())-1;
    while(L<=R){
        string c=s.substr(L,1);
        if(c==" "||c=="\t"||c=="\r"||c=="\n") L++; else break;
    }
    while(R>=L){
        string c=s.substr(R,1);
        if(c==" "||c=="\t"||c=="\r"||c=="\n") R--; else break;
    }
    if(R<L) return "";
    return s.substr(L,R-L+1);
}
string NormalizeTranslation(const string &in raw){
    string t = TrimBoth(raw);
    while(t.length()>=2 && (t.substr(0,2)=="**" || t.substr(0,2)=="__")) t = TrimBoth(t.substr(2));
    while(t.length()>=2 && (t.substr(t.length()-2,2)=="**" || t.substr(t.length()-2,2)=="__")) t = TrimBoth(t.substr(0,t.length()-2));
    if(t.length()>=6 && t.substr(0,3)=="```" && t.substr(t.length()-3,3)=="```") t = TrimBoth(t.substr(3, t.length()-6));
    if(t.length()>=6 && t.substr(0,3)=="'''" && t.substr(t.length()-3,3)=="'''") t = TrimBoth(t.substr(3, t.length()-6));
    array<array<string>> pairs = { {"\"","\""}, {"“","”"}, {"'","'"}, {"‘","’"}, {"《","》"}, {"【","】"}, {"[","]"}, {"(",")"} };
    for(uint i=0;i<pairs.length();i++){
        string a=pairs[i][0], b=pairs[i][1];
        if(t.length()>=2 && t.substr(0,a.length())==a && t.substr(t.length()-b.length(),b.length())==b){
            t = TrimBoth(t.substr(a.length(), t.length()-a.length()-b.length()));
            break;
        }
    }
    array<string> pref = {"翻译：","翻译:","译文：","译文:","译：","译:","Translation:","translation:","Trans:","TL:","T/L:"};
    bool cleaned=true;
    for(int loop=0; loop<2 && cleaned; ++loop){
        cleaned=false;
        string t2 = TrimBoth(t);
        while(t2.length()>=2 && (t2.substr(0,2)=="**" || t2.substr(0,2)=="__")) t2 = TrimBoth(t2.substr(2));
        if(t2.length()>=1 && (t2.substr(0,1)=="【" || t2.substr(0,1)=="[")) t2 = TrimBoth(t2.substr(1));
        for(uint i=0;i<pref.length();i++){
            string p = pref[i];
            if(t2.length()>=int(p.length()) && t2.substr(0,p.length())==p){
                t = TrimBoth(t2.substr(p.length()));
                cleaned=true; break;
            }
        }
    }
    array<string> preambles = {"好的","当然","以下是","让我来","我会为您","请继续提供","翻译如下","为您翻译如下"};
    string t2 = t; bool hit=false;
    for(uint i=0;i<preambles.length();i++){
        string p = preambles[i];
        if(t2.length()>=p.length() && t2.substr(0,p.length())==p){
            int cut=-1; for(int k=0;k<int(t2.length());k++){ string ch=t2.substr(k,1); if(ch=="\n"||ch==":"||ch=="："){ cut=k; break; } }
            if(cut>=0 && cut+1<int(t2.length())) t2 = TrimBoth(t2.substr(cut+1)); else t2 = "";
            hit=true; break;
        }
    }
    if(hit) t = t2;
    return t;
}

/* =========================  上下文管理  ========================== */
void SaveCtx(){
    string pack="";
    for(uint i=0;i<ctx_src.length();i++){
        string tgt = (i<ctx_tgt.length()? ctx_tgt[i] : "");
        pack += ctx_src[i] + "\x01" + tgt + "\x02";
    }
    HostSaveString("llm_ctx_pack", pack);
}
void LoadCtx(){
    ctx_src.resize(0); ctx_tgt.resize(0);
    string pack=HostLoadString("llm_ctx_pack","");
    if(pack == "") return;
    array<string> pairs=SplitString(pack,"\x02");
    for(uint i=0;i<pairs.length();i++){
        if(pairs[i] == "") continue;
        array<string> kv=SplitString(pairs[i],"\x01");
        if(kv.length()==2){ ctx_src.insertLast(kv[0]); ctx_tgt.insertLast(kv[1]); }
    }
}
void PushCtx(const string &in src, const string &in tgt){
    if(!CTX_ENABLE) return;
    ctx_src.insertLast(src); ctx_tgt.insertLast(tgt);
    while(int(ctx_src.length())>CTX_MAX_ITEMS){ ctx_src.removeAt(0); if(ctx_tgt.length()>0) ctx_tgt.removeAt(0); }
    int total=0; for(uint i=0;i<ctx_src.length();i++){ total+=ctx_src[i].length(); if(CTX_INCLUDE_TRANSLATION && i<ctx_tgt.length()) total+=ctx_tgt[i].length(); }
    while(total>CTX_MAX_CHARS && ctx_src.length()>0){
        total -= ctx_src[0].length() + (CTX_INCLUDE_TRANSLATION && ctx_tgt.length()>0 ? ctx_tgt[0].length() : 0);
        ctx_src.removeAt(0); if(ctx_tgt.length()>0) ctx_tgt.removeAt(0);
    }
    SaveCtx();
}
void AppendFewShotHistory(array<string> &inout msgs){
    if(!CTX_ENABLE) return;
    for(uint i=0;i<ctx_src.length();i++){
        msgs.insertLast("{\"role\":\"user\",\"content\":\""+JsonEscape(ctx_src[i])+"\"}");
        if(CTX_INCLUDE_TRANSLATION && i<ctx_tgt.length()){
            msgs.insertLast("{\"role\":\"assistant\",\"content\":\""+JsonEscape(ctx_tgt[i])+"\"}");
        }
    }
}

/* ========================  登录 / 登出  ========================= */
string ServerLogin(string User, string Pass){
    string in_model=User.Trim(); string in_key=Pass.Trim();
    if(in_model == "") in_model=CFG_DEFAULT_MODEL_NAME;
    selected_model=in_model; api_key=in_key;
    HostSaveString("api_key_sglang", api_key);
    HostSaveString("selected_model_sglang", selected_model);
    HostPrintUTF8("{$CP0=Settings saved (model & API key).$}\n");
    return "200 ok";
}
void ServerLogout(){
    api_key=""; selected_model=CFG_DEFAULT_MODEL_NAME;
    // Clear few-shot history to avoid stale context 清空 few-shot 防止历史污染
    ctx_src.resize(0); ctx_tgt.resize(0);
    HostSaveString("llm_ctx_pack","");
    HostSaveString("api_key_sglang","");
    HostSaveString("selected_model_sglang",selected_model);
    HostPrintUTF8("{$CP0=Successfully logged out (context cleared).$}\n");
}

/* =========================  翻译主流程  ========================= */
string Translate(string Text, string &in SrcLang, string &in DstLang){
    selected_model = HostLoadString("selected_model_sglang", CFG_DEFAULT_MODEL_NAME);
    api_key        = HostLoadString("api_key_sglang",        CFG_DEFAULT_API_KEY);
    if(api_url.Trim() == ""){
        HostPrintUTF8("{$CP0=Configure the API URL in the script's user config section.$}\n");
        return "";
    }
    if(selected_model.Trim() == ""){
        HostPrintUTF8("{$CP0=Set the model name via PotPlayer's login dialog.$}\n");
        return "";
    }

    if(DstLang == "" || DstLang=="{$CP949=자동 감지$}{$CP950=自動檢測$}{$CP0=Auto Detect$}"){
        HostPrintUTF8("{$CP0=Target language not specified.$}\n"); return "";
    }
    string UNICODE_RLE="\u202B";
    if(SrcLang == "" || SrcLang=="{$CP949=자동 감지$}{$CP950=自動檢測$}{$CP0=Auto Detect$}") SrcLang="";

    string system_prompt = "你是一名专业的影视字幕译者。将用户提供的字幕文本";
    if(SrcLang != "") system_prompt += "从" + SrcLang;
    system_prompt += "翻译成" + DstLang + "。严格遵守：\n";
    system_prompt += "1) 仅输出译文，不要任何解释或前后缀（禁止输出“翻译：/译文：/Translation:”等标签）；\n";
    system_prompt += "2) 不能使用引号、星号、代码块或 Markdown 标记包裹译文；\n";
    system_prompt += "3) 保留时间码/人名/括号/行内标签与顺序；\n";
    system_prompt += "4) 术语、人名保持前后一致；\n";
    system_prompt += "5) 口语可微调以通顺，但不得增删事实；\n";
    system_prompt += "6) 输入若为空或仅为标签，则原样返回。";

    string user_content = Text; // Send source only 只发原文

    array<string> msgs;
    msgs.insertLast("{\"role\":\"system\",\"content\":\""+JsonEscape(system_prompt)+"\"}");
    AppendFewShotHistory(msgs);
    msgs.insertLast("{\"role\":\"user\",\"content\":\""+JsonEscape(user_content)+"\"}");
    string messages_json="["; for(uint i=0;i<msgs.length();i++){ messages_json+=msgs[i]; if(i+1<msgs.length()) messages_json+=","; } messages_json+="]";

    string opt=""; if(OVERRIDE_TEMPERATURE>=0.0f){ opt += "\"temperature\":"+("" + OVERRIDE_TEMPERATURE)+","; }
    string requestData = "{"
        "\"model\":\""+JsonEscape(selected_model)+"\","
        "\"messages\":"+messages_json+","
        + opt +
        "\"stream\":false"
    "}";

    string headers="Content-Type: application/json";
    if(api_key != "") headers += "\r\nAuthorization: Bearer " + api_key;

    string resp=HostUrlGetString(api_url, UserAgent, headers, requestData);
    if(resp == ""){ HostPrintUTF8("{$CP0=Translation request failed.$}\n"); return ""; }

    JsonReader R; JsonValue Root;
    if(!R.parse(resp, Root)){ HostPrintUTF8("{$CP0=Failed to parse API response.$}\n"); return ""; }
    JsonValue choices=Root["choices"];
    if(choices.isArray() && choices.size()>0 && choices[0]["message"]["content"].isString()){
        string translated_raw = choices[0]["message"]["content"].asString();
        string translated = NormalizeTranslation(translated_raw);
        if(DstLang=="fa"||DstLang=="ar"||DstLang=="he") translated = UNICODE_RLE + translated;
        SrcLang="UTF8"; DstLang="UTF8";
        PushCtx(Text, translated); // Save cleaned pair to ctx 用净化后文本入库
        return translated;
    }
    HostPrintUTF8("{$CP0=Translation failed.$}\n");
    return "";
}

/* ============================  生命周期  ============================ */
void OnInitialize(){
    HostPrintUTF8("{$CP0=Self-hosted LLM translator loaded.$}\n");
    api_key        = HostLoadString("api_key_sglang",        CFG_DEFAULT_API_KEY);
    selected_model = HostLoadString("selected_model_sglang", CFG_DEFAULT_MODEL_NAME);
    LoadCtx();
}
void OnFinalize(){
    HostPrintUTF8("{$CP0=Plugin unloaded.$}\n");
}
