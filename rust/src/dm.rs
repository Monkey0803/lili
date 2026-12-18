// Wire types adapted from GiliGili crates/adapter/src/bilibili/danmaku.rs.
use prost::Message;
use serde_json::json;
#[derive(Message)]
struct WireSegment {
    #[prost(message, repeated, tag = "1")]
    comments: Vec<WireDanmaku>,
    #[prost(int32, tag = "2")]
    state: i32,
}

#[derive(Message)]
struct WireDanmaku {
    #[prost(int64, tag = "1")]
    id: i64,
    #[prost(int32, tag = "2")]
    progress: i32,
    #[prost(int32, tag = "3")]
    mode: i32,
    #[prost(int32, tag = "4")]
    font_size: i32,
    #[prost(uint32, optional, tag = "5")]
    color: Option<u32>,
    #[prost(string, tag = "6")]
    user_hash: String,
    #[prost(string, tag = "7")]
    text: String,
    #[prost(int32, tag = "9")]
    weight: i32,
    #[prost(string, tag = "12")]
    id_str: String,
    #[prost(int64, tag = "15")]
    likes: i64,
    #[prost(string, tag = "22")]
    animation: String,
    #[prost(int32, tag = "24")]
    colorful: i32,
}

pub fn decode(bytes: &[u8]) -> Option<String> {
    let mut rows = WireSegment::decode(bytes).ok()?.comments;
    rows.retain(|v| (1..=6).contains(&v.mode) && v.progress >= 0 && !v.text.is_empty());
    rows.sort_by_key(|v| v.progress);
    let data: Vec<_> = rows
        .into_iter()
        .map(|v| {
            json!({
                "at":v.progress, "text":v.text.chars().take(80).collect::<String>(),
                "color":format!("#{:06x}", v.color.unwrap_or(0xffffff) & 0xffffff)
            })
        })
        .collect();
    serde_json::to_string(&data).ok()
}
#[test]
fn segment_order() {
    let comments = [700, 100]
        .map(|progress| WireDanmaku {
            progress,
            mode: 1,
            text: "测试".into(),
            ..Default::default()
        })
        .into_iter()
        .collect();
    let bytes = WireSegment { comments, state: 0 }.encode_to_vec();
    assert!(decode(&bytes).unwrap().starts_with("[{\"at\":100,"));
    assert!(decode(b"<html>").is_none());
}
