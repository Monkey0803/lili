// Wire types adapted from GiliGili crates/adapter/src/bilibili/danmaku.rs.
use prost::Message;
use serde_json::{Value, json};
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

// Mode 7 uses a positional array. Never execute script comments (mode 8).
fn advanced(text: &str) -> Option<(String, Value)> {
    // Bound the positional JSON before serde expands each element into a Value.
    const MAX_MOTION_BYTES: usize = 8 * 1024;
    if text.len() > MAX_MOTION_BYTES {
        return None;
    }
    let fields: Vec<Value> = serde_json::from_str(text).ok()?;
    let number = |i: usize| {
        let item = fields.get(i)?;
        item.as_f64()
            .or_else(|| item.as_str()?.parse().ok())
            .filter(|n| n.is_finite())
    };
    let coord = |n: f64, base: f64| if n.abs() <= 1. { n } else { n / base };
    let x = coord(number(0)?, 672.);
    let y = coord(number(1)?, 438.);
    let alpha = fields.get(2)?.as_str()?.split_once('-')?;
    let duration = (number(3)? * 1000.).clamp(1., 30000.);
    let content = fields.get(4)?.as_str()?.chars().take(160).collect();
    Some((
        content,
        json!({
            "x": x, "y": y,
            "endX": number(7).map_or(x, |n| coord(n, 672.)),
            "endY": number(8).map_or(y, |n| coord(n, 438.)),
            "duration": duration, "movement": number(9).unwrap_or(duration).max(1.),
            "delay": number(10).unwrap_or_default().max(0.),
            "rotation": number(5).unwrap_or_default().to_radians(),
            "from": alpha.0.parse::<f64>().ok()?.clamp(0., 1.),
            "to": alpha.1.parse::<f64>().ok()?.clamp(0., 1.)
        }),
    ))
}

pub fn decode(bytes: &[u8]) -> Option<String> {
    let mut rows = WireSegment::decode(bytes).ok()?.comments;
    rows.retain(|v| (1..=7).contains(&v.mode) && v.progress >= 0 && !v.text.is_empty());
    rows.sort_by_key(|v| v.progress);
    let data: Vec<_> = rows
        .into_iter()
        .filter_map(|v| {
            let (text, motion) = if v.mode == 7 {
                advanced(&v.text)?
            } else {
                (v.text.chars().take(100).collect(), Value::Null)
            };
            let mut row = json!({
                "at":v.progress, "text":text, "level":v.weight.clamp(0, 10),
                "id":if v.id_str.is_empty() { v.id.to_string() } else { v.id_str },
                "sender":v.user_hash,
                "color":format!("#{:06x}", v.color.unwrap_or(0xffffff) & 0xffffff)
            });
            if v.mode == 7 {
                row["motion"] = motion;
            }
            Some(row)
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

#[test]
fn motion_and_ids() {
    let comments =
        [r#"[336,219,"1-0",2,"字幕",45,0,0.9,1,300,50]"#, "bad"].map(|text| WireDanmaku {
            id: 9007199254740993,
            mode: 7,
            text: text.into(),
            weight: 7,
            ..Default::default()
        });
    let data = WireSegment {
        comments: comments.into(),
        state: 0,
    }
    .encode_to_vec();
    let rows: Value = serde_json::from_str(&decode(&data).unwrap()).unwrap();
    assert_eq!(rows.as_array().unwrap().len(), 1);
    assert_eq!(rows[0]["id"], "9007199254740993");
    assert_eq!(rows[0]["level"], 7);
    assert_eq!(rows[0]["motion"]["x"], 0.5);
    assert_eq!(rows[0]["motion"]["duration"], 2000.);
}

#[test]
fn oversized_motion_is_skipped_before_json_expansion() {
    let text = format!(r#"[0,0,"1-0",45,"caption",{}0]"#, "0,".repeat(8192));
    assert!(advanced(&text).is_none());
    let (_, motion) = advanced(r#"[0,0,"1-0",45,"caption"]"#).unwrap();
    assert_eq!(motion["duration"], 30000.);
}
