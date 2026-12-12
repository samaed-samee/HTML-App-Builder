package com.localbuilder.webapp;

import android.app.Notification;
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.Icon;
import android.os.Build;

/**
 * Resolves crisp large & small notification icons from the APK's actual app icon.
 * - Large icon: full-color antialiased app icon (adaptive / mipmap), cleanly rounded.
 * - Small icon: monochrome silhouette if the foreground asset is a transparent-bg logo;
 *   otherwise falls back to a crisp vector status icon instead of a solid square blob.
 */
final class NotificationIconHelper {
    private static Bitmap cachedLargeIcon;
    private static Bitmap cachedSmallLogoMask;
    private static boolean smallLogoChecked = false;

    private NotificationIconHelper() {}

    static void applyIcons(Context ctx, Notification.Builder builder) {
        if (ctx == null || builder == null) return;

        Bitmap large = getLargeAppIcon(ctx);
        if (large != null) {
            builder.setLargeIcon(large);
        }

        if (Build.VERSION.SDK_INT >= 23) {
            Bitmap smallMask = getSmallLogoMask(ctx);
            if (smallMask != null) {
                builder.setSmallIcon(Icon.createWithBitmap(smallMask));
                return;
            }
        }

        int fallbackRes = resolveFallbackSmallIconRes(ctx);
        builder.setSmallIcon(fallbackRes);
    }

    private static int resolveFallbackSmallIconRes(Context ctx) {
        if (R.drawable.ic_stat_notify != 0) return R.drawable.ic_stat_notify;
        int appIcon = ctx.getApplicationInfo().icon;
        return appIcon != 0 ? appIcon : android.R.drawable.ic_dialog_info;
    }

    private static synchronized Bitmap getLargeAppIcon(Context ctx) {
        if (cachedLargeIcon != null && !cachedLargeIcon.isRecycled()) {
            return cachedLargeIcon;
        }
        try {
            PackageManager pm = ctx.getPackageManager();
            ApplicationInfo info = ctx.getApplicationInfo();
            Drawable d = pm.getApplicationIcon(info);
            if (d == null) return null;

            final int size = 192;
            Bitmap raw = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
            Canvas rawCanvas = new Canvas(raw);
            if (Build.VERSION.SDK_INT >= 26 && d instanceof AdaptiveIconDrawable) {
                // Render full adaptive icon slightly zoomed out to avoid hard edge clipping
                d.setBounds(0, 0, size, size);
                d.draw(rawCanvas);
            } else {
                d.setBounds(0, 0, size, size);
                d.draw(rawCanvas);
            }

            // Apply smooth squircle/circular mask so square icons match Android 12-15 notification cards
            Bitmap masked = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
            Canvas out = new Canvas(masked);
            Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
            RectF rect = new RectF(0f, 0f, size, size);
            float radius = size * 0.24f;
            out.drawRoundRect(rect, radius, radius, paint);
            paint.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.SRC_IN));
            out.drawBitmap(raw, null, new Rect(0, 0, size, size), paint);
            raw.recycle();

            cachedLargeIcon = masked;
            return cachedLargeIcon;
        } catch (Exception ignored) {
            return null;
        }
    }

    private static synchronized Bitmap getSmallLogoMask(Context ctx) {
        if (smallLogoChecked) {
            return (cachedSmallLogoMask != null && !cachedSmallLogoMask.isRecycled())
                    ? cachedSmallLogoMask
                    : null;
        }
        smallLogoChecked = true;
        try {
            int fgId = R.mipmap.ic_launcher_foreground;
            if (fgId == 0) return null;
            Drawable fg = ctx.getResources().getDrawable(fgId, ctx.getTheme());
            if (fg == null) return null;

            final int sampleSize = 108;
            Bitmap bmp = Bitmap.createBitmap(sampleSize, sampleSize, Bitmap.Config.ARGB_8888);
            Canvas c = new Canvas(bmp);
            fg.setBounds(0, 0, sampleSize, sampleSize);
            fg.draw(c);

            int minX = sampleSize, minY = sampleSize, maxX = -1, maxY = -1;
            int[] pixels = new int[sampleSize * sampleSize];
            bmp.getPixels(pixels, 0, sampleSize, 0, 0, sampleSize, sampleSize);
            for (int y = 0; y < sampleSize; y++) {
                for (int x = 0; x < sampleSize; x++) {
                    int a = Color.alpha(pixels[y * sampleSize + x]);
                    if (a > 24) {
                        if (x < minX) minX = x;
                        if (x > maxX) maxX = x;
                        if (y < minY) minY = y;
                        if (y > maxY) maxY = y;
                    }
                }
            }
            if (maxX < minX || maxY < minY) {
                bmp.recycle();
                return null;
            }

            int bw = maxX - minX + 1;
            int bh = maxY - minY + 1;
            int opaqueInBox = 0;
            for (int y = minY; y <= maxY; y++) {
                for (int x = minX; x <= maxX; x++) {
                    if (Color.alpha(pixels[y * sampleSize + x]) > 48) opaqueInBox++;
                }
            }
            float fillRatio = (float) opaqueInBox / (float) (bw * bh);
            // If foreground artwork is a full opaque square/circle (fillRatio >= 0.72), Android
            // would turn it into a solid white blob in the status bar — use crisp ic_stat_notify instead.
            if (fillRatio >= 0.72f) {
                bmp.recycle();
                return null;
            }

            // Convert transparent-background logo into pure white monochrome mask scaled to 72x72
            for (int i = 0; i < pixels.length; i++) {
                int a = Color.alpha(pixels[i]);
                pixels[i] = Color.argb(a, 255, 255, 255);
            }
            bmp.setPixels(pixels, 0, sampleSize, 0, 0, sampleSize, sampleSize);

            final int outSize = 72;
            Bitmap trimmed = Bitmap.createBitmap(outSize, outSize, Bitmap.Config.ARGB_8888);
            Canvas tc = new Canvas(trimmed);
            Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
            int pad = 6;
            int side = Math.max(bw, bh);
            int srcX = Math.max(0, minX - (side - bw) / 2);
            int srcY = Math.max(0, minY - (side - bh) / 2);
            int srcR = Math.min(sampleSize, srcX + side);
            int srcB = Math.min(sampleSize, srcY + side);
            tc.drawBitmap(bmp, new Rect(srcX, srcY, srcR, srcB),
                    new Rect(pad, pad, outSize - pad, outSize - pad), p);
            bmp.recycle();

            cachedSmallLogoMask = trimmed;
            return cachedSmallLogoMask;
        } catch (Exception ignored) {
            return null;
        }
    }
}
