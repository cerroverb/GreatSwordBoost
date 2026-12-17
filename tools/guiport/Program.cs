// Converts a HUD layout file (.gui) of the Ascendance beta, format 950041, to the format this game reads, 850041.
//
//   guiport names   <game .gui> ...        list property and element names (beta clips only store their hashes)
//   guiport resave  <in.gui> <out.gui>     read and write again without changes (tests the reader and writer)
//   guiport convert <in.gui> <out.gui>     beta file to game file
//   guiport dump    <in.gui>               print everything in the file as text, for comparing two files
//
// Set the environment variable CLIPNAMES to a text file with one property name per line, so hashes can be turned back into names.
using System.Collections;
using System.Reflection;
using ReeLib;
using ReeLib.Clip;
using ReeLib.Gui;

const uint GameFormat = 850041;
const int PlainKeyType = 3;
const int CompactKeyType = 4;       // only exists in the beta

switch (args[0])
{
    case "names":
        var names = args.Skip(1).SelectMany(path => AllNames(Load(path)));
        foreach (var name in names.Distinct().Order()) Console.WriteLine(name);
        break;
    case "resave":
        Save(Load(args[1]), args[2]);
        break;
    case "convert":
        var gui = Load(args[1]);
        ConvertToGameFormat(gui);
        Save(gui, args[2]);
        break;
    case "dump":
        Dump(Load(args[1]));
        break;
}

static GuiFile Load(string path)
{
    var gui = new GuiFile(new FileHandler(new MemoryStream(File.ReadAllBytes(path)), path));
    gui.Read();
    foreach (var clip in Clips(gui)) clip.OmitEmptyExtraData = true;
    return gui;
}

static void Save(GuiFile gui, string path)
{
    var stream = new MemoryStream();
    gui.WriteTo(new FileHandler(stream, path));
    File.WriteAllBytes(path, stream.ToArray());
}

static IEnumerable<EmbeddedClip> Clips(GuiFile gui) => gui.Containers.SelectMany(c => c.Clips).Select(c => c.clip);

// Property names come from the game's own files; track names are names of elements, which the beta file itself still has in full.
static IEnumerable<string> AllNames(GuiFile gui) =>
    Clips(gui).SelectMany(clip => clip.Properties).Select(p => p.Info.FunctionName)
        .Concat(gui.Containers.SelectMany(c => c.Elements).Select(e => e.Name))
        .Concat(gui.Containers.Select(c => c.Info.Name))
        .Append(gui.RootViewElement.Name)
        .Where(name => name.Length > 0 && !name.StartsWith('#') && !name.Contains('\n'));

static void ConvertToGameFormat(GuiFile gui)
{
    gui.Header.version = GameFormat;
    foreach (var clip in Clips(gui))
    {
        foreach (var property in clip.Properties)
        {
            if (property.Info.FunctionName.StartsWith('#')) throw new Exception("unknown property name " + property.Info.FunctionName);
            if (property.ExtraKeys?.Count > 0) throw new Exception("extra keys are not converted: " + property.Info.FunctionName);
            var keyType = property.Info.KeyType;
            property.Info.flags = 0; // the beta stores the key type one bit higher
            property.Info.Version = ClipVersion.MHWilds;
            property.Info.KeyType = keyType == CompactKeyType ? PlainKeyType : keyType;
            foreach (var key in (property.Keys ?? []).Concat(property.ExtraKeys ?? []))
            {
                key.Version = ClipVersion.MHWilds;
                if (key is NoHermiteKey { WasCompact: true } plain) SetKeyLengthOne(plain);
            }
        }
        foreach (var track in clip.Tracks) track.Version = ClipVersion.MHWilds;
        foreach (var info in clip.ClipInfoList) info.Version = ClipVersion.MHWilds;
        clip.ExtraPropertyData.Version = ClipVersion.MHWilds;
        clip.Header.uknCount3 = 0; // number of compact keys, which this game does not have
        clip.Version = ClipVersion.MHWilds;
    }
}

// "Length one" is 4 in most compact keys and 2 in those of the small integer types; the long form always has 2.
// Every key in the HUD files has length one. Anything else is not understood, so it stops the conversion.
static void SetKeyLengthOne(NoHermiteKey key)
{
    if ((int)key.flags is not (2 or 4)) throw new Exception("unexpected key flags " + key.flags);
    key.flags = (KeyBase.KeyFlags)2;
}

static void Dump(GuiFile gui)
{
    foreach (var container in gui.Containers)
    {
        Console.WriteLine($"CONTAINER {container.Info.Name} {container.Info.ClassName}");
        foreach (var element in container.Elements) DumpElement(element);
        foreach (var attribute in container.Attributes1) Console.WriteLine($"  parameter {attribute.Name} {attribute.Tag} {attribute.State} {attribute.PropertyType} = {attribute.Value}");
        foreach (var attribute in container.Attributes2) Console.WriteLine($"  binding {attribute.Classname} {attribute.StateName} {attribute.propertyType} items {attribute.Items.Count}");
        foreach (var clip in container.Clips)
        {
            Console.WriteLine($"  STATE {clip.name} default={clip.IsDefault} next={clip.NextClip?.name} frames={clip.clip.FrameCount}");
            foreach (var track in clip.clip.Tracks)
                foreach (var property in track.Properties) DumpProperty(track.Name, property, "    ");
        }
    }
    DumpElement(gui.RootViewElement);
    foreach (var x in gui.AttributeOverrides) Console.WriteLine($"OVERRIDE {x.TargetClassname} {string.Join(",", x.TargetIDs.Select(id => id.AsID))} {x}");
    foreach (var x in gui.LinkedGUIs) Console.WriteLine("LINKED " + x);
    foreach (var x in gui.Resources) Console.WriteLine("RESOURCE " + x);
}

static void DumpElement(Element element)
{
    Console.WriteLine($"  ELEMENT {element.Name} {element.ClassName} id={element.ID.AsID} container={element.ContainerID.AsID} data={element.ElementData.Length}");
    foreach (var attribute in element.Attributes) Console.WriteLine($"    {attribute.Name} {attribute.PropertyType} = {attribute.Value}");
    foreach (var attribute in element.ExtraAttributes) Console.WriteLine($"    extra {attribute.Name} {attribute.PropertyType} = {attribute.Value}");
    foreach (var state in element.ExtraStateRefs) Console.WriteLine($"    state reference {state.Name} = {state.Value}");
}

static void DumpProperty(string track, Property property, string indent)
{
    Console.WriteLine($"{indent}{track}.{property.Info.FunctionName} {property.Info.DataType} {property.Info.startFrame}-{property.Info.endFrame}");
    foreach (var key in property.Keys ?? []) Console.WriteLine($"{indent}  {key.frame} {DescribeKey(key)}");
    foreach (var child in property.ChildProperties ?? []) DumpProperty(track, child, indent + "  ");
}

static string DescribeKey(KeyBase key) =>
    key.GetType().Name + " " + string.Join(" ", key.GetType().GetFields(BindingFlags.Instance | BindingFlags.Public)
        .Where(f => f.Name is "interpolation" or "flags" or "unknown" or "rate" or "value" or "reserved")
        .Select(f => f.Name + "=" + f.GetValue(key))) + " " + key.GetType().GetProperty("Value")?.GetValue(key);
