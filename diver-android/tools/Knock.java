// Asks Instagram, X and Reddit the plain way Diver's own lines do: one TLS socket, HTTP/1.1.
import java.io.*; import java.net.*; import java.util.*; import java.util.regex.*; import javax.net.ssl.*;
public class Knock {
  static String[] ask(String m, String url, String body, String... h) throws Exception {
    URI u=new URI(url); long t=System.nanoTime(); try (SSLSocket s=(SSLSocket)SSLSocketFactory.getDefault().createSocket(u.getHost(),443)) { s.setSoTimeout(8000);
      StringBuilder b=new StringBuilder(m+" "+u.getRawPath()+(u.getRawQuery()==null?"":"?"+u.getRawQuery())+" HTTP/1.1\r\nHost: "+u.getHost()+"\r\nConnection: close\r\nAccept: */*\r\n"); if(Arrays.stream(h).noneMatch(x->x.startsWith("User-Agent"))) b.append("User-Agent: Diver/1.2\r\n"); for(String x:h) b.append(x+"\r\n"); if(body!=null) b.append("Content-Type: application/x-www-form-urlencoded\r\nContent-Length: "+body.length()+"\r\n"); b.append("\r\n"); if(body!=null) b.append(body);
      s.getOutputStream().write(b.toString().getBytes("ISO-8859-1")); byte[] a=s.getInputStream().readAllBytes(); String r=new String(a,"ISO-8859-1"); int i=r.indexOf("\r\n\r\n"); String head=r.substring(0,i); String first=head.split("\r\n")[0]; Matcher l=Pattern.compile("(?i)\nlocation: (.*)").matcher(head);
      return new String[]{first+" "+(System.nanoTime()-t)/1000000+" ms "+a.length+(l.find()?" -> "+l.group(1).trim():""), r.substring(i+4)}; } }
  static String g(String r,String s){ Matcher m=Pattern.compile(r).matcher(s); return m.find()?m.group(m.groupCount()):null; }
  static void say(String w,String[] a,String... has){ StringBuilder b=new StringBuilder(w+": "+a[0]); for(String x:has) b.append(" | ").append(x).append(" ").append(a[1].contains(x)); System.out.println(b); }
  public static void main(String[] v) throws Exception {
    String P="/r/analog/s/hKrTTvFVwZ", B="User-Agent: Mozilla/5.0 (Linux; Android 16; SM-S928B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36";
    for (String h : new String[]{"www.reddit.com","embed.reddit.com","reddit.com","old.reddit.com","sh.reddit.com","m.reddit.com","amp.reddit.com","new.reddit.com","np.reddit.com","i.reddit.com"}) for (String m : new String[]{"GET","HEAD"}) try { say(m+" "+h, ask(m,"https://"+h+P,null)); } catch(Exception e){System.out.println(h+" "+e);}
    say("chrome ua", ask("GET","https://www.reddit.com"+P,null,B)); say("chrome ua nav", ask("GET","https://www.reddit.com"+P,null,B,"Sec-Fetch-Mode: navigate","Sec-Fetch-Dest: document","Sec-Fetch-Site: none","Upgrade-Insecure-Requests: 1","Accept-Language: en-US,en;q=0.9"));
    say("oembed", ask("GET","https://www.reddit.com/oembed?url=https://www.reddit.com"+P,null)); say("oembed full", ask("GET","https://www.reddit.com/oembed?url=https://www.reddit.com/r/analog/comments/179exao/x/",null)); say("gallery", ask("GET","https://www.reddit.com/gallery/ib32hm",null)); say("redd.it", ask("GET","https://redd.it/179exao",null)); say("embed media", ask("GET","https://embed.reddit.com/r/analog/comments/179exao/",null));
  }
}
