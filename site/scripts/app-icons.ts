// 滚动叙事区用的应用图标：取自 simple-icons（图标数据 CC0；各品牌商标归其所有）。
// 构建时把路径和品牌色直接写进 HTML：圆角方块品牌色底 + 白色（浅色底用深色）字形。
import {
	siAlipay,
	siBaidu,
	siBilibili,
	siDiscord,
	siDouban,
	siFacebook,
	siFigma,
	siHuawei,
	siInstagram,
	siKuaishou,
	siLine,
	siMeituan,
	siNeteasecloudmusic,
	siNetflix,
	siNotion,
	siPinterest,
	siReddit,
	siSinaweibo,
	siSnapchat,
	siSpotify,
	siSteam,
	siTaobao,
	siTelegram,
	siTiktok,
	siTwitch,
	siWechat,
	siWhatsapp,
	siX,
	siXiaohongshu,
	siXiaomi,
	siYoutube,
	siZhihu,
} from "simple-icons";

export type AppIcon = { hex: string; path: string; dark: boolean };

// 浅色品牌底（黄、亮绿等）上白色字形看不清，改用深色字形。
const isLight = (hex: string): boolean => {
	const r = parseInt(hex.slice(0, 2), 16) / 255;
	const g = parseInt(hex.slice(2, 4), 16) / 255;
	const b = parseInt(hex.slice(4, 6), 16) / 255;
	return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.68;
};

const pick = (icons: { hex: string; path: string }[]): AppIcon[] =>
	icons.map((i) => ({ hex: i.hex, path: i.path, dark: isLight(i.hex) }));

// 国内、国外交错排，飞进来铺满屏幕时配色更均匀。
export const APP_ICONS: AppIcon[] = pick([
	siWechat,
	siYoutube,
	siBilibili,
	siInstagram,
	siXiaohongshu,
	siTiktok,
	siSinaweibo,
	siFacebook,
	siZhihu,
	siWhatsapp,
	siTaobao,
	siTelegram,
	siAlipay,
	siDiscord,
	siNeteasecloudmusic,
	siSpotify,
	siMeituan,
	siNetflix,
	siXiaomi,
	siReddit,
	siKuaishou,
	siX,
	siBaidu,
	siSnapchat,
	siDouban,
	siTwitch,
	siHuawei,
	siSteam,
	siPinterest,
	siLine,
	siNotion,
	siFigma,
]);
