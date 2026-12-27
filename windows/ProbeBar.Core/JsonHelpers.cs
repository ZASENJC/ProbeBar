using System.Globalization;
using System.Text.Json;

namespace ProbeBar.Core;

internal static class JsonHelpers
{
    public static bool TryGetProp(JsonElement obj, string name, out JsonElement val)
    {
        if (obj.ValueKind == JsonValueKind.Object && obj.TryGetProperty(name, out val))
            return true;
        val = default;
        return false;
    }

    public static bool? StrictBool(JsonElement el) => el.ValueKind switch
    {
        JsonValueKind.True => true,
        JsonValueKind.False => false,
        _ => null
    };

    public static string? OptionalString(JsonElement el) => el.ValueKind switch
    {
        JsonValueKind.String => el.GetString(),
        JsonValueKind.Number => el.GetRawText(),
        _ => null
    };

    public static string GetString(JsonElement obj, string name) =>
        TryGetProp(obj, name, out var el) ? (OptionalString(el) ?? "") : "";

    public static string GetStringAny(JsonElement obj, params string[] names)
    {
        foreach (var n in names)
        {
            if (TryGetProp(obj, n, out var el))
            {
                var s = OptionalString(el);
                if (s is not null) return s;
            }
        }
        return "";
    }

    public static double? OptionalDouble(JsonElement el)
    {
        if (el.ValueKind == JsonValueKind.Number && el.TryGetDouble(out var d) && double.IsFinite(d))
            return d;
        if (el.ValueKind == JsonValueKind.String)
        {
            var s = el.GetString()?.Trim();
            if (!string.IsNullOrEmpty(s)
                && double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed)
                && double.IsFinite(parsed))
                return parsed;
        }
        return null;
    }

    public static double GetDouble(JsonElement obj, string name) =>
        TryGetProp(obj, name, out var el) ? (OptionalDouble(el) ?? 0) : 0;

    public static ulong? OptionalUInt64(JsonElement el)
    {
        if (el.ValueKind == JsonValueKind.Number)
        {
            if (el.TryGetUInt64(out var u)) return u;
            if (el.TryGetDouble(out var d) && double.IsFinite(d) && d >= 0)
                return d >= ulong.MaxValue ? ulong.MaxValue : (ulong)d;
            return null;
        }
        if (el.ValueKind == JsonValueKind.String)
        {
            var s = el.GetString()?.Trim();
            if (string.IsNullOrEmpty(s)) return null;
            if (ulong.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out var u)) return u;
            if (double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out var d) && double.IsFinite(d) && d >= 0)
                return d >= ulong.MaxValue ? ulong.MaxValue : (ulong)d;
        }
        return null;
    }

    public static ulong GetUInt64(JsonElement obj, string name) =>
        TryGetProp(obj, name, out var el) ? (OptionalUInt64(el) ?? 0) : 0;

    public static ulong GetUInt64Any(JsonElement obj, params string[] names)
    {
        foreach (var n in names)
        {
            if (TryGetProp(obj, n, out var el))
            {
                var u = OptionalUInt64(el);
                if (u is not null) return u.Value;
            }
        }
        return 0;
    }

    public static int GetInt(JsonElement obj, string name)
    {
        if (!TryGetProp(obj, name, out var el)) return 0;
        if (el.ValueKind == JsonValueKind.Number && el.TryGetInt32(out var i)) return i;
        if (el.ValueKind == JsonValueKind.Number && el.TryGetDouble(out var d) && double.IsFinite(d)) return (int)d;
        if (el.ValueKind == JsonValueKind.String && int.TryParse(el.GetString()?.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var s))
            return s;
        return 0;
    }
}
