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
    for (String c : new String[]{"BtOvDOfhvRr","CDg_6Y1pxWu","DhiqznWOt0j","DhnW19kDRMc","DhkBMRDFPog"}) try { say("instagram "+c, ask("GET","https://www.instagram.com/p/"+c+"/embed/captioned/",null), "contextJSON", "shortcode_media", "EmbeddedMediaImage"); } catch(Exception e){System.out.println(c+" "+e);}
    for (String A : new String[]{"564058920086577","29204099802589017"}) try { String[] p=ask("GET","https://www.instagram.com/reels/audio/"+A+"/",null); String l=g("\\[\"LSD\",\\[\\],\\{\"token\":\"([^\"]+)\"",p[1]); say("audio page "+l,p,"og:title"); say("audio "+A, ask("POST","https://www.instagram.com/api/v1/clips/music/","audio_cluster_id="+A+"&original_sound_audio_asset_id="+A+"&__a=1&lsd="+l,"X-FB-LSD: "+l),"progressive_download_url"); } catch(Exception e){System.out.println(e);}
    say("instagram short", ask("GET","https://www.instagram.com/share/reel/BARSSL4rTu",null));
    for (String c : new String[]{"r/analog/comments/179exao/x/","r/araragi/comments/ib32hm/x/","r/Unexpected/comments/1cl9h0u/x/"}) try { say("reddit "+c, ask("GET","https://embed.reddit.com/"+c,null), "redd.it", "gallery-carousel", "shreddit-player"); } catch(Exception e){System.out.println(c+" "+e);}
    say("reddit short", ask("GET","https://www.reddit.com/r/analog/s/hKrTTvFVwZ",null)); say("reddit mpd", ask("GET","https://v.redd.it/a2mdj5d57qyc1/DASHPlaylist.mpd",null),"BaseURL"); say("reddit jpg", ask("GET","https://i.redd.it/ppt5yciyipgb1.jpg",null));
    String[] a=ask("POST","https://api.x.com/1.1/guest/activate.json","","Authorization: Bearer "+v[0]); say("x guest",a,"guest_token"); String t=g("guest_token\":\"(\\d+)",a[1]); say("x post", ask("GET","https://x.com/i/api/graphql/2ICDjqPd81tulZcYrtpTuQ/TweetResultByRestId?"+v[1],null,"Authorization: Bearer "+v[0],"x-guest-token: "+t),"video_info","media_url_https"); say("x fx", ask("GET","https://api.fxtwitter.com/status/1801338077618524583",null),"video.twimg.com");
  }
}
