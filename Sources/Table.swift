import Foundation

struct Issue: LocalizedError {
    var why: String
    init(_ s: String) { why = s }
    var errorDescription: String? { why }
}
func fmt(_ x: Double, _ n: Int = 5) -> String {
    x.isFinite ? String(format: "%.*g",n,x == 0 ? 0 : x) : "NA"
}
func val(_ s: String) -> Double? {
    guard let n = Double(s.trimmingCharacters(in:.whitespacesAndNewlines)), n.isFinite else { return nil }
    return n
}
func letter(_ i: Int) -> String {
    (i >= 26 ? letter(i/26-1) : "") + String(UnicodeScalar(i%26+65)!)
}
enum Theme: String, Codable, CaseIterable { case color, red, amber, green }
enum Style: String, Codable, CaseIterable { case damaged, worn, normal }
enum Output: String, CaseIterable { case raw, crt, console }
enum Kind: String, Codable, CaseIterable {
    case scatter, line, bar, hist, box, heatmap, volcano, pca
    case violin, strip, mean, paired, density, ecdf
    case corr, qq, residual, bland, forest, km
    var groups: Bool { [.heatmap,.box,.pca,.violin,.strip,.mean,.paired,.density,.ecdf,.corr].contains(self) }
    var groupedAxis:Bool { [.bar,.box,.violin,.strip,.mean,.paired].contains(self) }
    var single:Bool { self == .qq || self == .hist }
    var description:String {
        switch self {
        case .scatter:return "Scatter / X Y"
        case .line:return "Line / X Y"
        case .bar:return "Bars / current column"
        case .hist:return "Histogram / current column"
        case .box:return "Box / groups"
        case .heatmap:return "Heatmap / matrix"
        case .volcano:return "Volcano / log2FC + p"
        case .pca:return "PCA / rows = observations"
        case .violin:return "Violin / median + quartiles"
        case .strip:return "Dot strip / raw observations"
        case .mean:return "Mean + error / SD, SEM, CI"
        case .paired:return "Paired / rows = subjects"
        case .density:return "Density / Gaussian kernel"
        case .ecdf:return "ECDF / cumulative fraction"
        case .corr:return "Pearson matrix / variables"
        case .qq:return "Normal Q-Q / current column"
        case .residual:return "OLS residuals / X Y"
        case .bland:return "Bland-Altman / method A B"
        case .forest:return "Forest / estimate lower upper"
        case .km:return "Kaplan-Meier / time event"
        }
    }
    static let pages:[[Kind]] = [
        [.scatter,.line,.bar,.hist,.box,.heatmap,.volcano,.pca],
        [.violin,.strip,.mean,.paired,.density,.ecdf],
        [.corr,.qq,.residual,.bland,.forest,.km]
    ]
}
enum ErrorBar:String,Codable {case sd,sem,ci
}
struct Table: Codable {
    var names: [String], rows: [[String]]
    var firstIsID:Bool
    init(names:[String],rows:[[String]]) {
        self.names=names;self.rows=rows
        let first=names[0].lowercased().trimmingCharacters(in:.whitespaces)
        firstIsID = names.count>1 && (["id","sample","sample id","sample_id","样本","编号"].contains(first) ||
            !rows.contains(where:{val($0[0]) != nil}))
    }
    var numeric: [Int] {
        names.indices.filter { c in !(firstIsID && c==0) && rows.contains { val($0[c]) != nil } }
    }
    func id(_ c:Int) -> String {
        if c == 0 && firstIsID { return "ID" }
        let code=letter(c - (firstIsID ? 1 : 0))
        return code=="ID" && firstIsID ? "ID_" : code
    }
    func col(_ token:String) throws -> Int {
        if let i = names.indices.first(where: { id($0) == token.uppercased() }) ??
            names.firstIndex(where: { $0.lowercased() == token.lowercased() }) { return i }
        throw Issue("Unknown column: \(token)")
    }
    func vector(_ c:Int) -> [Double] { rows.compactMap { val($0[c]) } }
    func pairs(_ x:Int,_ y:Int) -> [(Double,Double)] {
        rows.compactMap { if let a=val($0[x]), let b=val($0[y]) { return (a,b) }; return nil }
    }
    static func read(_ u:URL, header:Bool? = nil) throws -> Table {
        guard (try u.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0) < 32*1024*1024 else { throw Issue("File exceeds 32 MB") }
        let data = try Data(contentsOf:u)
        let utf16 = data.starts(with:[255,254]) || data.starts(with:[254,255])
        guard let text=String(data:data,encoding:utf16 ? .utf16 : .utf8), !text.contains("\0") else { throw Issue("Save as UTF-8 CSV / TSV") }
        var outside = Set<Character>(), inQuote = false
        for ch in text {
            if ch == "\"" { inQuote.toggle() }
            if inQuote { continue }
            if ch.isNewline { break }
            if ch=="," || ch==";" || ch=="\t" { outside.insert(ch) }
        }
        let sep: Unicode.Scalar = outside.contains("\t") || u.pathExtension.lowercased()=="tsv" ? "\t" : (outside.contains(";") && !outside.contains(",") ? ";" : ",")
        var records = [[String]](), row = [String](), field = "", quoted=false, closed=false, cr=false
        func finish() { row.append(field);field="";closed=false }
        func newline() {
            finish()
            if row.count>1 || !row[0].isEmpty { records.append(row) }
            row=[]
        }
        var cells=0
        for ch in text.unicodeScalars {
            if ch == "\u{FEFF}" { continue }
            if cr && ch=="\n" { cr=false; continue }
            cr=false
            if quoted {
                if ch=="\"" { quoted=false;closed=true } else { field.unicodeScalars.append(ch) }
            } else if ch==sep { finish(); cells+=1 }
            else if ch=="\n" || ch=="\r" { newline();cr = ch=="\r";cells+=1 }
            else if ch=="\"" && (field.isEmpty || closed) {
                if closed { field.append("\"") }
                quoted=true;closed=false
            } else if closed {
                if ch != " " { throw Issue("Unexpected text after quote at row \(records.count+1)") }
            } else { field.unicodeScalars.append(ch) }
            if cells>2_000_000 || row.count>=1024 { throw Issue("Limit: 2M cells / 1024 columns") }
        }
        guard !quoted else { throw Issue("Unclosed CSV quote") }
        newline()
        guard let first=records.first else { throw Issue("Empty file") }
        let headerFlag = header ?? (!first.contains(where: { val($0) != nil }) && records.count>1)
        var names = headerFlag ? records.removeFirst() : first.indices.map { "Col "+letter($0) }
        for i in names.indices where names[i].isEmpty { names[i]="Col "+letter(i) }
        guard !records.isEmpty else { throw Issue("No rows. Try open0 for no header") }
        if let i=records.firstIndex(where: { $0.count != names.count }) {
            throw Issue("Row \(i+1): \(records[i].count) fields, expected \(names.count)")
        }
        return Table(names:names,rows:records)
    }
    func csv() -> Data {
        func line(_ row:[String]) -> String {
            row.map { "\"" + $0.replacingOccurrences(of:"\"",with:"\"\"") + "\"" }.joined(separator:",")+"\r\n"
        }
        var out=Data(line(names).utf8)
        for r in rows { out.append(contentsOf:line(r).utf8) }
        return out
    }
}
struct Book: Codable {
    var name:String, table:Table, selected:[Int]
    var chart:Kind? = nil, fit=false, fourPL=false, grid=true, title="", xlabel="", ylabel=""
    var xrange:[Double]? = nil, yrange:[Double]? = nil
    var bins:Int? = nil
    var errorBar:ErrorBar?
    var reference:Double?
    func validate() throws {
        let t=table
        guard name==(name as NSString).lastPathComponent, !t.rows.isEmpty, !t.names.isEmpty, t.names.count<=1024,
              t.rows.allSatisfy({$0.count==t.names.count}),
              selected.allSatisfy(t.names.indices.contains), Set(selected).count==selected.count,
              [xrange,yrange].compactMap({$0}).allSatisfy({$0.count==2 && $0[1]>$0[0] && ($0[1]-$0[0]).isFinite}),
              (2...80).contains(bins ?? 10) else {throw Issue("Invalid project")}
    }
}
struct Project: Codable { var version=1; var book:Book; var palette:Theme; var style:Style }

